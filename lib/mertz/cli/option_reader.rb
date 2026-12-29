# typed: strict
# frozen_string_literal: true

require "optparse"

module Mertz
  class CLI
    # Adds options to a parser that keep their names when they are given, such as "bpm".
    class Switches
      extend T::Sig

      NAME = T.let(/\A--((?:no-)?[a-z]+)/, Regexp)

      sig { params(parser: OptionParser, given: T::Set[String]).void }
      def initialize(parser, given:)
        @parser = parser
        @given = given
      end

      # words are those of OptionParser#on.
      sig { params(words: T.untyped, found: T.proc.params(value: T.untyped).void).void }
      def on(*words, &found)
        name = T.must(words.grep(String).filter_map { |word| word[NAME, 1] }.first)
        T.unsafe(@parser).on(*words) do |value|
          @given << name
          found.call(value)
        end
      end
    end

    # Reads the command line into Options.
    class OptionReader
      extend T::Sig

      # What makes sense for each number. Six strings have six notes, and a neck joins the body at the twelfth fret. The
      # tempo is that of Source::TEMPOS.
      RANGES = T.let(
        {
          "stretch" => 0.5..2.0,
          "voices" => 1..6,
          "capo" => 0..12,
          "pickup" => 0..,
          "bpm" => 10..600,
          "transpose" => -36..36,
          "difficulty" => Grading::Grade::LEVELS,
          "limit" => 1..
        }.freeze,
        T::Hash[String, T::Range[Numeric]]
      )
      MOST_BEATS = 32

      METER = T.let(%r{\A(\d+)/(2|4|8|16)\z}, Regexp)

      sig { params(options: Options).void }
      def initialize(options)
        @options = options
      end

      sig { returns(OptionParser) }
      def parser
        OptionParser.new do |parser|
          parser.program_name = "mertz"
          parser.version = VERSION
          parser.banner = "#{USAGE}\n#{MORE}\nOptions:"
          add_options(Switches.new(parser, given: @options.given))
        end
      end

      private

      sig { params(on: Switches).void }
      def add_options(on)
        score_options(on)
        chord_options(on)
        harmony_options(on)
        tab_options(on)
        arranging_options(on)
        sound_options(on)
        version_options(on)
        difficulty_option(on)
        listening_options(on)
        output_options(on)
        setup_options(on)
      end

      # What the score is, and the guitar it is for.
      sig { params(on: Switches).void }
      def score_options(on)
        on.on("--key KEY", "key of the music, such as G or Em") { |key| @options.key = key }
        on.on(
          "--tuning NAME",
          "standard, drop-d, drop-d-g, lute, or six pitches"
        ) { |name| @options.tuning = name }
        on.on(
          "--guitar",
          "the score is guitar notation on a plain treble clef, sounding an octave lower"
        ) {
          @options.guitar = true
        }
        on.on("--stretch FACTOR", Float, "hand size, 1.1 for a large hand") { |factor|
          @options.stretch = within("stretch", factor)
        }
      end

      # What a chord may be.
      sig { params(on: Switches).void }
      def chord_options(on)
        on.on("--melody PITCH", "highest note of a voicing") { |pitch| @options.melody = pitch }
        on.on("--bass PITCH", "lowest note of a voicing") { |pitch| @options.bass = pitch }
        on.on("--voices N", Integer, "notes in a chord, or inner notes to add with fill") { |count|
          @options.voices = within("voices", count)
        }
      end

      # How to join chords and fill them in.
      sig { params(on: Switches).void }
      def harmony_options(on)
        on.on("--strategy A,B", Array, "blend only these ways") { |names|
          @options.strategies = names.map(&:to_sym)
        }
        on.on("--style NAME", "blend in one style: #{Harmonizing::Blender::STYLES.join(", ")}") { |name|
          @options.style = name.to_sym
        }
        on.on("--rhythm NAME", "fill as #{Harmonizing::ChordFiller::RHYTHMS.join(", ")}") { |name|
          @options.rhythm = rhythm_from(name)
        }
        on.on(
          "--chords LIST",
          "chords for fill, bars split by |: \"G | C D7 | G\""
        ) { |list| @options.chords = list }
      end

      # Where the notes of a tab go.
      sig { params(on: Switches).void }
      def tab_options(on)
        on.on("--transpose N", "semitones, or auto for the key that suits it best") { |shift|
          @options.transpose = shift_from(shift)
        }
        on.on("--capo N", Integer, "fret of the capo, for music that is played as written") { |fret|
          @options.capo = within("capo", fret)
        }
        on.on(
          "--pickup BEATS",
          Float,
          "quarter notes before the first full bar"
        ) { |beats|
          @options.pickup = within("pickup", beats)
        }
      end

      # What to arrange, and how.
      sig { params(on: Switches).void }
      def arranging_options(on)
        on.on("--measures FROM-TO", "only these, such as 9-24") { |place|
          @options.measures = Arranging::Piano::Plan.measures(place)
        }
        on
          .on(
            "--tune WHERE",
            [*Arranging::Solo::Division::KINDS, :found],
            "keep the tune whole over a ringing bass: voice (the first part), top, found (what moves like a voice), or slow " \
              "(over quick figures)"
          ) { |kind| @options.tune = kind }
      end

      # What the plucking hand can do with a note that lasts.
      sig { params(on: Switches).void }
      def sound_options(on)
        patterns = Arranging::Finishing::Tremolo::PATTERNS
        on
          .on(
            "--tremolo [PATTERN]",
            patterns,
            "pluck long notes of the tune over and over, as #{patterns.join(", ")}"
          ) { |pattern| @options.tremolo = pattern || patterns.first }
        on.on("--harmonics", "play slow, high notes as harmonics") { @options.harmonics = true }
      end

      # What is playing in it.
      sig { params(on: Switches).void }
      def kinds_of_recording(on)
        on.on("--sections", "a recording of many instruments, or one that changes speed") {
          @options.sections = true
        }
        on.on("--piano", "a recording of a piano and nothing else, which takes its time") {
          @options.sections = @options.piano = true
        }
        on.on("--no-piano", "don't try the model for pianos, which takes longer") { @options.piano = false }
      end

      # For recordings that aren't one guitar at one speed.
      sig { params(on: Switches).void }
      def recording_options(on)
        kinds_of_recording(on)
        on
          .on("--beside RECORDING", "another recording of the same song, to find the tune and confirm flourishes") { |
              name
            |
            @options.sections = true
            @options.beside = name
          }
      end

      # More than one tab at once.
      sig { params(on: Switches).void }
      def version_options(on)
        recording_options(on)
        on.on("--levels", "an easy version, one about as hard as the music is, and a full one") {
          @options.levels = true
        }
        on.on("--segments", "only the longest parts that are below ABRSM Grade 6") {
          @options.segments = true
        }
        on.on("--practice", "also exercises for the hardest measures") { @options.practice = true }
        on.on("--insights", "what you need to know to play it well") { @options.insights = true }
        on.on("--odd", "places that sound like mistakes") { @options.odd = true }
        on.on("--duet", "for two guitars, the tune and the accompaniment") {
          @options.duet = true
        }
      end

      sig { params(on: Switches).void }
      def difficulty_option(on)
        on
          .on(
            "--difficulty N",
            "the hardest it may be, 1 to 10; notes are left out to get there. Or playable, the usual one, or full"
          ) { |level| @options.difficulty = difficulty_from(level) }
        on.on(
          "--highlight MEASURES",
          "may be harder than that, such as 45-52; repeat for more, or none"
        ) { |place| add_highlight(place) }
      end

      sig { params(level: String).returns(Arranging::Difficulty) }
      def difficulty_from(level)
        words = Arranging::DIFFICULTY_WORDS
        word = words.find { |one| one.to_s == level }
        return word if word

        unless level.match?(/\A\d+\z/)
          raise Error, "--difficulty can be a number from 1 to 10, #{words.join(" or ")}"
        end

        within("difficulty", level.to_i)
      end

      sig { params(place: String).void }
      def add_highlight(place)
        found = @options.highlights || []
        found += [Arranging::Piano::Plan.measures(place)] unless place == "none"
        @options.highlights = found
      end

      # The number, if it is one that makes sense.
      sig {
        type_parameters(:N).params(name: String, number: T.type_parameter(:N)).returns(T.type_parameter(:N))
      }
      def within(name, number)
        range = RANGES.fetch(name)
        return number if range.cover?(T.unsafe(number))

        last = T.let(range.end, T.nilable(Numeric))
        raise(
          Error,
          last ? "--#{name} goes from #{range.begin} to #{last}" : "--#{name} can't be less than #{range.begin}"
        )
      end

      sig { params(name: String).returns(Symbol) }
      def rhythm_from(name)
        rhythms = Harmonizing::ChordFiller::RHYTHMS
        rhythms.find { |rhythm| rhythm.to_s == name } or
          raise(Error, "--rhythm can be #{rhythms.join(", ")}")
      end

      # What a recording or a MIDI file can't say.
      sig { params(on: Switches).void }
      def listening_options(on)
        on.on(
          "--bpm N",
          Float,
          "beats a minute, for a recording or instead of what a file says"
        ) { |bpm| @options.bpm = within("bpm", bpm) }
        on.on("--meter N/N", "beats in a measure of a recording, such as 3/4") { |meter|
          @options.meter = meter_from(meter)
        }
        on.on("--plan FILE", "another plan than SONG-plan.yml") { |path|
          @options.plan = path
        }
        on.on("--against TAB", "someone else's text tab of the same piece, for check") { |path|
          @options.against = path
        }
      end

      # What to print and where.
      sig { params(on: Switches).void }
      def output_options(on)
        on.on("--limit N", Integer, "how many results to show") { |count|
          @options.limit = within("limit", count)
        }
        on
          .on(
            "-o",
            "--out FILE",
            "write here; tab can be " \
              "#{Tabs::Export::KINDS.join(" ")}, or - to print it, and -o again for more"
          ) do |path|
            @options.files += [path]
          end

        on.on("--json", "print JSON") { @options.json = true }
      end

      # What setup may do.
      sig { params(on: Switches).void }
      def setup_options(on)
        on.on("--yes", "setup installs programs without asking, also with sudo") { @options.yes = true }
        on.on("--check", "setup only says what is missing") { @options.check = true }
      end

      sig { params(text: String).returns(T.any(Integer, String)) }
      def shift_from(text)
        return text if text == Arranging::Converter::AUTO

        unless text.match?(/\A-?\d+\z/)
          raise Error, "--transpose takes a number of semitones, or auto"
        end

        within("transpose", text.to_i)
      end

      sig { params(text: String).returns([Integer, Integer]) }
      def meter_from(text)
        match = METER.match(text)
        raise Error, "--meter takes two numbers, such as 3/4" unless match

        beats = match[1].to_i
        raise Error, "--meter has from 1 to #{MOST_BEATS} beats" unless beats.between?(1, MOST_BEATS)

        [beats, match[2].to_i]
      end
    end
  end
end
