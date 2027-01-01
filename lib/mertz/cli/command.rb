# typed: strict
# frozen_string_literal: true

module Mertz
  class CLI
    # What the commands share: the arguments, and the score or MIDI file they work on.
    class Command
      extend T::Sig
      extend T::Helpers

      abstract!

      T::Sig::WithoutRuntime.sig { params(options: Options, arguments: T::Array[String]).void }
      def initialize(options, arguments)
        @options = options
        @arguments = arguments
      end

      sig { abstract.params(command: String).returns(T.nilable(Answer)) }
      def answer(command)
      end

      private

      # Raises before any work if a file can't be written, or if it would replace one that it is made from.
      T::Sig::WithoutRuntime.sig {
        params(paths: T::Array[String], from: T::Array[String], kinds: T::Array[String]).void
      }
      def check_outputs(paths, from:, kinds: Tabs::Export::KINDS)
        paths.each do |path|
          unless kinds.include?(Tabs::Export.kind_of(path))
            raise Error, "Can't write #{path}: use one of #{kinds.join(" ")}"
          end

          Tabs::Export.check_place(path)
          if from.any? { |one| File.identical?(one, path) }
            raise Error, "#{path} is what this is made from, and would be lost. Choose another name."
          end
        end
      end

      # Such as "1 note" and "2 notes".
      T::Sig::WithoutRuntime.sig { params(number: Integer, name: String).returns(String) }
      def counted(number, name) = "#{number} #{name}#{"s" unless number == 1}"

      # What was found about the start of a MIDI file.
      T::Sig::WithoutRuntime.sig { params(beats: Float).returns(String) }
      def pickup_line(beats)
        "Counted a pickup of #{beat_name(beats)} #{beats > 1 ? "quarter notes" : "quarter note"}, which the file doesn't " \
          "mention. For none, add --pickup 0."
      end

      # The argument at a place on the command line. what says what it should be.
      T::Sig::WithoutRuntime.sig { params(index: Integer, what: String).returns(String) }
      def argument(index, what:)
        @arguments[index] or
          raise(
            Error,
            "Give #{what}. Run mertz with no arguments to see how to use it."
          )
      end

      # At the pitch where it sounds. What was found out goes beside the answer, which a program may read.
      T::Sig::WithoutRuntime.sig { returns(Scores::Score) }
      def score
        found = Scores::Score.new(argument(0, what: "a score"), guitar: @options.guitar)
        if @options.guitar.nil? && found.guitar_page?
          $stderr.puts(
            "Read as guitar notation, which sounds an octave lower than it is written. If it isn't, add --no-guitar."
          )
        end

        found
      end

      T::Sig::WithoutRuntime.sig { returns(Guitar::Fretboard) }
      def board = @board ||= T.let(
        Guitar::Fretboard.new(tuning: @options.tuning || "standard", stretch: @options.stretch),
        T.nilable(Guitar::Fretboard)
      )

      # How many notes a voicing may have.
      T::Sig::WithoutRuntime.sig { returns(T::Range[Integer]) }
      def sizes
        voices = @options.voices
        voices ? voices..voices : Guitar::Fretboard::FULL_CHORDS
      end

      T::Sig::WithoutRuntime.sig { returns(String) }
      def midi
        path = argument(0, what: "a MIDI file")
        raise Error, "#{path}: no such file" unless File.file?(path)

        File.binread(path)
      end

      # A chord symbol, or a shape such as x32010 whose notes name the chord.
      T::Sig::WithoutRuntime.sig { params(text: String).returns([Theory::Chord, T.nilable(Guitar::Shape)]) }
      def read_chord(text)
        return [Theory::Chord.parse(text), nil] if text.match?(/\A[A-G]/)

        shape = board.parse_shape(text)
        chord = Theory::Chord.identify(
          shape.midis.map { |midi| midi % OCTAVE },
          bass: T.must(shape.midis.first) % OCTAVE
        )
        raise Error, "Can't name the chord in #{text}. Give its symbol instead." unless chord

        [chord, shape]
      end

      T::Sig::WithoutRuntime.sig { params(voicing: Guitar::Voicing).returns(T::Hash[Symbol, T.untyped]) }
      def describe(voicing)
        {
          chord: voicing.chord.to_s,
          shape: voicing.shape.to_s,
          notes: voicing.pitches.map(&:to_s),
          missing: voicing.missing
        }
      end

      # Beats read better without a trailing .0.
      T::Sig::WithoutRuntime.sig { params(beat: Numeric).returns(String) }
      def beat_name(beat) = format("%.2f", beat).sub(/\.?0+\z/, "")
    end
  end
end
