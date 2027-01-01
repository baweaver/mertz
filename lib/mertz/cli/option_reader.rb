# typed: strict
# frozen_string_literal: true

require "optparse"

module Mertz
  class CLI
    # Adds options to a parser that keep their names when they are given, such as "bpm".
    class Switches
      extend T::Sig

      NAME = T.let(/\A--(?:\[no-\])?([a-z]+)/, Regexp)

      T::Sig::WithoutRuntime.sig { params(parser: OptionParser, given: T::Set[String]).void }
      def initialize(parser, given:)
        @parser = parser
        @given = given
      end

      # words are those of OptionParser#on.
      T::Sig::WithoutRuntime.sig { params(words: T.untyped, found: T.proc.params(value: T.untyped).void).void }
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

      # Letters for the name of an option in the help.
      WIDTH = 26

      METER = T.let(%r{\A(\d+)/(2|4|8|16)\z}, Regexp)

      T::Sig::WithoutRuntime.sig { params(options: Options).void }
      def initialize(options)
        @options = options
      end

      T::Sig::WithoutRuntime.sig { returns(OptionParser) }
      def parser
        OptionParser.new do |parser|
          parser.program_name = "mertz"
          parser.version = VERSION
          add_options(Switches.new(parser, given: @options.given))
        end
      end

      # What to print for somebody who asks for help: what most people need, or the :options or the :tools.
      T::Sig::WithoutRuntime.sig { params(topic: T.nilable(Symbol)).returns(String) }
      def help(topic: nil)
        case topic
        when :options
          options_help
        when :tools
          tools_help
        else
          [USAGE, section("What no file can tell:") { |on| wishes(on) }, MORE].join(
            "\n"
          )
        end
      end

      private

      T::Sig::WithoutRuntime.sig { returns(String) }
      def options_help
        [
          section("Overrule what Mertz finds:") { |on| finding_options(on) },
          section("Printed music, from a PDF or a picture:") { |on| page_options(on) },
          section("Recordings with more in them than one guitar at one speed:") { |on| recording_options(on) },
          section("How to play it:") { |on|
            playing_options(on)
            plan_options(on)
          },
          section("More to know:") { |on| telling_options(on) }
        ].join("\n")
      end

      T::Sig::WithoutRuntime.sig { returns(String) }
      def tools_help
        options = section("Options:") { |on|
          chord_options(on)
          harmony_options(on)
          tool_options(on)
        }
        [TOOLS, options].join("\n")
      end

      # The options that a block adds, under a title.
      T::Sig::WithoutRuntime.sig { params(title: String, blk: T.proc.params(on: Switches).void).returns(String) }
      def section(title, &blk)
        parser = OptionParser.new(nil, WIDTH, "  ")
        blk.call(Switches.new(parser, given: Set.new))
        [title, *parser.summarize.map(&:chomp), ""].join("\n")
      end

      # Every option there is.
      T::Sig::WithoutRuntime.sig { params(on: Switches).void }
      def add_options(on)
        wishes(on)
        page_options(on)
        recording_options(on)
        finding_options(on)
        plan_options(on)
        playing_options(on)
        telling_options(on)
        chord_options(on)
        harmony_options(on)
        tool_options(on)
      end

      # What no file can tell.
      T::Sig::WithoutRuntime.sig { params(on: Switches).void }
      def wishes(on)
        output_option(on)
        difficulty_option(on)
        on.on("--levels", "an easy version, one about as hard as the music is, and a full one") {
          @options.levels = true
        }
        on.on("--measures FROM-TO", "only these, such as 9-24") { |place|
          @options.measures = Arranging::Piano::Plan.measures(place)
        }
        on.on("--bpm N", Float, "beats a minute, for a recording or instead of what a file says") { |bpm|
          @options.bpm = within("bpm", bpm)
        }
        on.on("--duet", "for two guitars, the tune and the accompaniment") { @options.duet = true }
        on.on("--practice", "also exercises for the hardest measures") { @options.practice = true }
      end

      T::Sig::WithoutRuntime.sig { params(on: Switches).void }
      def output_option(on)
        kinds = Tabs::Export::KINDS.join(" ")
        on.on("-o", "--out FILE", "write here, as #{kinds}, or - to print it. Repeat it for more") { |path|
          @options.files += [path]
        }
      end

      T::Sig::WithoutRuntime.sig { params(on: Switches).void }
      def difficulty_option(on)
        on
          .on(
            "--difficulty N",
            "the hardest it may be, 1 to 10; notes are left out to get there. Or playable, the usual one, or full"
          ) { |level| @options.difficulty = difficulty_from(level) }
      end

      # For printed music.
      T::Sig::WithoutRuntime.sig { params(on: Switches).void }
      def page_options(on)
        on.on("--pages FROM-TO", "only these pages of a PDF, such as 3-5") { |pages|
          @options.pages = Arranging::Piano::Plan.measures(pages)
        }
        on.on("--score FILE", "keep the score that was read from a page, as .musicxml, to correct it") { |path|
          unless File.extname(path) == ".musicxml"
            raise Error, "--score writes MusicXML, so its file has to end in .musicxml"
          end

          @options.score = path
        }
      end

      # What is playing in a recording.
      T::Sig::WithoutRuntime.sig { params(on: Switches).void }
      def kinds_of_recording(on)
        on.on("--sections", "a recording of many instruments, or one that changes speed") { @options.sections = true }
        on
          .on(
            "--[no-]piano",
            "a recording of a piano and nothing else, which is never in time; or don't try the model for pianos, which takes " \
              "longer"
          ) { |piano|
            @options.piano = piano
            @options.sections = true if piano
          }
      end

      # How to listen to one.
      T::Sig::WithoutRuntime.sig { params(on: Switches).void }
      def recording_options(on)
        kinds_of_recording(on)
        on
          .on("--beside RECORDING", "another recording of the same song, to find the tune and confirm flourishes") { |
              name
            |
            @options.sections = true
            @options.beside = name
          }
        on.on("--meter N/N", "beats in a measure of a recording, such as 3/4") { |meter|
          @options.meter = meter_from(meter)
        }
      end

      # What Mertz finds out by itself.
      T::Sig::WithoutRuntime.sig { params(on: Switches).void }
      def finding_options(on)
        on
          .on(
            "--tune WHERE",
            [*Arranging::Solo::Division::KINDS, :found],
            "where the tune is: voice, the first part; top, the highest notes; found, what moves like a voice; or slow, " \
              "over quick figures"
          ) { |kind| @options.tune = kind }
        on.on("--pickup BEATS", Float, "quarter notes before the first full bar, or 0 for none") { |beats|
          @options.pickup = within("pickup", beats)
        }
        on.on("--key KEY", "key of the music, such as G or Em") { |key| @options.key = key }
        on.on("--transpose N", "semitones from where it is written, or auto for the key that suits it best") { |shift|
          @options.transpose = shift_from(shift)
        }
        on.on("--tuning NAME", "standard, drop-d, drop-d-g, lute, or six pitches") { |name| @options.tuning = name }
      end

      # Other plans, and where a tab may be harder.
      T::Sig::WithoutRuntime.sig { params(on: Switches).void }
      def plan_options(on)
        on.on("--plan FILE", "another plan than SONG-plan.yml") { |path| @options.plan = path }
        on
          .on("--highlight MEASURES", "may be harder than the rest, such as 45-52; repeat for more, or none") { |place|
            add_highlight(place)
          }
      end

      # How to play it.
      T::Sig::WithoutRuntime.sig { params(on: Switches).void }
      def playing_options(on)
        patterns = Arranging::Finishing::Tremolo::PATTERNS
        on
          .on("--tremolo [PATTERN]", patterns, "pluck long notes of the tune over and over, as #{patterns.join(", ")}") { |
              pattern
            |
            @options.tremolo = pattern || patterns.first
          }
        on.on("--harmonics", "play slow, high notes as harmonics") { @options.harmonics = true }
        on.on("--capo N", Integer, "fret of the capo, for music that is played as written") { |fret|
          @options.capo = within("capo", fret)
        }
        on.on("--segments", "only the longest parts that are below ABRSM Grade 6") { @options.segments = true }
      end

      # What else to say about it.
      T::Sig::WithoutRuntime.sig { params(on: Switches).void }
      def telling_options(on)
        on.on("--insights", "what you need to know to play it well") { @options.insights = true }
        on.on("--odd", "places that sound like mistakes") { @options.odd = true }
        on.on("--json", "print JSON") { @options.json = true }
      end

      # What a chord may be.
      T::Sig::WithoutRuntime.sig { params(on: Switches).void }
      def chord_options(on)
        on.on("--melody PITCH", "highest note of a voicing") { |pitch| @options.melody = pitch }
        on.on("--bass PITCH", "lowest note of a voicing") { |pitch| @options.bass = pitch }
        on.on("--voices N", Integer, "notes in a chord, or inner notes to add with fill") { |count|
          @options.voices = within("voices", count)
        }
        on.on("--stretch FACTOR", Float, "hand size, 1.1 for a large hand") { |factor|
          @options.stretch = within("stretch", factor)
        }
      end

      # How to join chords and fill them in.
      T::Sig::WithoutRuntime.sig { params(on: Switches).void }
      def harmony_options(on)
        on.on("--strategy A,B", Array, "blend only these ways") { |names| @options.strategies = names.map(&:to_sym) }
        on.on("--style NAME", "blend in one style: #{Harmonizing::Blender::STYLES.join(", ")}") { |name|
          @options.style = name.to_sym
        }
        on.on("--rhythm NAME", "fill as #{Harmonizing::ChordFiller::RHYTHMS.join(", ")}") { |name|
          @options.rhythm = rhythm_from(name)
        }
        on.on("--chords LIST", "chords for fill, bars split by |: \"G | C D7 | G\"") { |list| @options.chords = list }
      end

      # For the tools and for setup.
      T::Sig::WithoutRuntime.sig { params(on: Switches).void }
      def tool_options(on)
        on
          .on(
            "--[no-]guitar",
            "the score is guitar notation on a plain treble clef, sounding an octave lower, or isn't"
          ) { |guitar| @options.guitar = guitar }
        on.on("--limit N", Integer, "how many results to show") { |count| @options.limit = within("limit", count) }
        on.on("--against TAB", "someone else's text tab of the same piece, for check") { |path|
          @options.against = path
        }
        on.on("--yes", "setup installs programs without asking, also with sudo") { @options.yes = true }
        on.on("--check", "setup only says what is missing") { @options.check = true }
      end

      T::Sig::WithoutRuntime.sig { params(level: String).returns(Arranging::Difficulty) }
      def difficulty_from(level)
        words = Arranging::DIFFICULTY_WORDS
        word = words.find { |one| one.to_s == level }
        return word if word

        unless level.match?(/\A\d+\z/)
          raise Error, "--difficulty can be a number from 1 to 10, #{words.join(" or ")}"
        end

        within("difficulty", level.to_i)
      end

      T::Sig::WithoutRuntime.sig { params(place: String).void }
      def add_highlight(place)
        found = @options.highlights || []
        found += [Arranging::Piano::Plan.measures(place)] unless place == "none"
        @options.highlights = found
      end

      # The number, if it is one that makes sense.
      T::Sig::WithoutRuntime.sig {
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

      T::Sig::WithoutRuntime.sig { params(name: String).returns(Symbol) }
      def rhythm_from(name)
        rhythms = Harmonizing::ChordFiller::RHYTHMS
        rhythms.find { |rhythm| rhythm.to_s == name } or
          raise(Error, "--rhythm can be #{rhythms.join(", ")}")
      end

      T::Sig::WithoutRuntime.sig { params(text: String).returns(T.any(Integer, String)) }
      def shift_from(text)
        return text if text == Arranging::Converter::AUTO

        unless text.match?(/\A-?\d+\z/)
          raise Error, "--transpose takes a number of semitones, or auto"
        end

        within("transpose", text.to_i)
      end

      T::Sig::WithoutRuntime.sig { params(text: String).returns([Integer, Integer]) }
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
