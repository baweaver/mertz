# typed: strict
# frozen_string_literal: true

require "optparse"

module Mertz
  class CLI
    # Reads the command line into Options.
    class OptionReader
      extend T::Sig

      METER = T.let(%r{\A(\d+)/(2|4|8|16)\z}, Regexp)

      sig { params(options: Options).void }
      def initialize(options)
        @options = options
      end

      sig { returns(OptionParser) }
      def parser
        OptionParser.new do |on|
          on.program_name = "mertz"
          on.version = VERSION
          on.banner = "#{USAGE}\n#{MORE}\nOptions:"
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
        end
      end

      private

      # What the score is, and the guitar it is for.
      sig { params(on: OptionParser).void }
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
          @options.stretch = factor
        }
      end

      # What a chord may be.
      sig { params(on: OptionParser).void }
      def chord_options(on)
        on.on("--melody PITCH", "highest note of a voicing") { |pitch| @options.melody = pitch }
        on.on("--bass PITCH", "lowest note of a voicing") { |pitch| @options.bass = pitch }
        on.on("--voices N", Integer, "notes in a chord, or inner notes to add with fill") { |count|
          @options.voices = count
        }
      end

      # How to join chords and fill them in.
      sig { params(on: OptionParser).void }
      def harmony_options(on)
        on.on("--strategy A,B", Array, "blend only these ways") { |names|
          @options.strategies = names.map(&:to_sym)
        }
        on.on("--style NAME", "blend in one style: #{Blender::STYLES.join(", ")}") { |name|
          @options.style = name.to_sym
        }
        on.on("--rhythm NAME", "fill as #{ChordFiller::RHYTHMS.join(", ")}") { |name|
          @options.rhythm = name.to_sym
        }
        on.on(
          "--chords LIST",
          "chords for fill, bars split by |: \"G | C D7 | G\""
        ) { |list| @options.chords = list }
      end

      # Where the notes of a tab go.
      sig { params(on: OptionParser).void }
      def tab_options(on)
        on.on("--transpose N", "semitones, or auto") { |shift|
          @options.transpose = shift_from(shift)
        }
        on.on("--capo N", Integer, "fret of the capo") { |fret| @options.capo = fret }
        on.on(
          "--pickup BEATS",
          Float,
          "quarter notes before the first full bar"
        ) { |beats|
          @options.pickup = beats
        }
      end

      # What to arrange, and how.
      sig { params(on: OptionParser).void }
      def arranging_options(on)
        on.on("--measures FROM-TO", "only these, such as 9-24") { |place|
          @options.measures = Arranging::Piano::Plan.measures(place)
        }
        on
          .on(
            "--tune WHERE",
            [*Arranging::Solo::Voices::KINDS, :found],
            "keep the tune whole over a ringing bass: voice (the first part), top, found (what moves like a voice), or slow " \
              "(over quick figures)"
          ) { |kind| @options.tune = kind }
      end

      # What the plucking hand can do with a note that lasts.
      sig { params(on: OptionParser).void }
      def sound_options(on)
        patterns = Arranging::Tremolo::PATTERNS
        on
          .on(
            "--tremolo [PATTERN]",
            patterns,
            "pluck long notes of the tune over and over, as #{patterns.join(", ")}"
          ) { |pattern| @options.tremolo = pattern || patterns.first }
        on.on("--harmonics", "play slow, high notes as harmonics") { @options.harmonics = true }
      end

      # What is playing in it.
      sig { params(on: OptionParser).void }
      def kinds_of_recording(on)
        on.on("--sections", "a recording of many instruments, or one that changes speed") {
          @options.sections = true
        }
        on.on("--piano", "a recording of a piano and nothing else, which Mertz hears much better") {
          @options.sections = @options.piano = true
        }
      end

      # For recordings that aren't one guitar at one speed.
      sig { params(on: OptionParser).void }
      def recording_options(on)
        kinds_of_recording(on)
        on.on("--beside RECORDING", "another recording of the same song, to confirm flourishes") { |name|
          @options.sections = true
          @options.beside = name
        }
        on
          .on(
            "--freedom N",
            Integer,
            "from 0, true to the recording, to 10, where a tune is written anew; 0 unless you say"
          ) { |freedom| @options.freedom = share_from(freedom) }
      end

      # Freedom also means that the recording is read by section.
      sig { params(freedom: Integer).returns(Float) }
      def share_from(freedom)
        raise Error, "--freedom goes from 0 to 10" unless freedom.between?(0, 10)

        @options.sections = true
        freedom / 10.0
      end

      # More than one tab at once.
      sig { params(on: OptionParser).void }
      def version_options(on)
        recording_options(on)
        on.on("--levels", "an easy version, one of moderate difficulty, and a full one") {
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

      sig { params(on: OptionParser).void }
      def difficulty_option(on)
        on.on(
          "--difficulty N",
          Integer,
          "the hardest it may be, 1 to 10; notes are left out to get there"
        ) { |level| @options.difficulty = level_from(level) }
        on.on(
          "--highlight MEASURES",
          "may be harder than that, such as 45-52; repeat for more, or none"
        ) { |place| add_highlight(place) }
      end

      sig { params(place: String).void }
      def add_highlight(place)
        found = @options.highlights || []
        found += [Arranging::Piano::Plan.measures(place)] unless place == "none"
        @options.highlights = found
      end

      sig { params(level: Integer).returns(Integer) }
      def level_from(level)
        return level if Arranging::Grade::LEVELS.cover?(level)

        raise Error, "--difficulty goes from 1 to 10"
      end

      # What a recording or a MIDI file can't say.
      sig { params(on: OptionParser).void }
      def listening_options(on)
        on.on(
          "--bpm N",
          Float,
          "beats a minute, for a recording or instead of what a file says"
        ) { |bpm| @options.bpm = bpm }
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
      sig { params(on: OptionParser).void }
      def output_options(on)
        on.on("--limit N", Integer, "how many results to show") { |count| @options.limit = count }
        on
          .on(
            "-o",
            "--out FILE",
            "write here; tab can be " \
              "#{Arranging::Export::KINDS.join(" ")}, and -o again for more"
          ) do |path|
            @options.files += [path]
          end

        on.on("--json", "print JSON") { @options.json = true }
      end

      sig { params(text: String).returns(T.any(Integer, String)) }
      def shift_from(text)
        return text if text == Arranging::Converter::AUTO

        unless text.match?(/\A-?\d+\z/)
          raise Error, "--transpose takes a number of semitones, or auto"
        end

        text.to_i
      end

      sig { params(text: String).returns([Integer, Integer]) }
      def meter_from(text)
        match = METER.match(text)
        raise Error, "--meter takes two numbers, such as 3/4" unless match

        [match[1].to_i, match[2].to_i]
      end
    end
  end
end
