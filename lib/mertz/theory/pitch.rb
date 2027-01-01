# typed: strict
# frozen_string_literal: true

module Mertz
  module Theory
    # steps on the line of fifths that a sharp adds
    SHARP = 7

    # Spells pitch classes on the line of fifths: ... Bb F C G D A E B F# ...
    # C is 0, each sharpward step adds 1. A chord's third is always 4 steps up and
    # its minor seventh 2 steps down, so correct spelling falls out of arithmetic.
    module Fifths
      extend T::Sig
      include Kernel

      LETTERS = T.let(%w[F C G D A E B].freeze, T::Array[String])
      SEMITONES_IN_FIFTH = 7

      # A key's notes run from 1 step flat of its tonic to 5 sharp.
      MIDDLE_OF_SCALE = 2
      NOTE_NAME = T.let(/\A([A-Ga-g])([#♯b♭]*)\z/, Regexp)

      module_function

      T::Sig::WithoutRuntime.sig { params(fifths: Integer).returns(String) }
      def spell(fifths)
        accidentals, letter = (fifths + 1).divmod(SHARP)
        marks = accidentals.negative? ? "b" * -accidentals : "#" * accidentals
        "#{LETTERS[letter]}#{marks}"
      end

      T::Sig::WithoutRuntime.sig { params(text: String).returns(Integer) }
      def parse(text)
        match = NOTE_NAME.match(text) or raise(Error, "Can't read the note name '#{text}'")

        letter = T.must(LETTERS.index(match[1].to_s.upcase))
        letter - 1 + SHARP * accidentals(match[2].to_s)
      end

      # Sharps minus flats in a string of accidentals.
      T::Sig::WithoutRuntime.sig { params(marks: String).returns(Integer) }
      def accidentals(marks) = marks.count("#♯") - marks.count("b♭")

      T::Sig::WithoutRuntime.sig { params(fifths: Integer).returns(Integer) }
      def pitch_class(fifths) = fifths * SEMITONES_IN_FIFTH % OCTAVE

      # The spelling of a pitch class that sits closest to a key. `signature` is the
      # number of sharps (positive) or flats (negative) in the key signature.
      T::Sig::WithoutRuntime.sig { params(pitch_class: Integer, signature: Integer).returns(Integer) }
      def nearest(pitch_class, signature: 0)
        base = pitch_class * SEMITONES_IN_FIFTH % OCTAVE
        spellings = [base - 2 * OCTAVE, base - OCTAVE, base, base + OCTAVE]
        T.must(spellings.min_by { |fifths| (fifths - signature - MIDDLE_OF_SCALE).abs })
      end
    end

    # A sounding pitch with its spelling. Middle C is C4, MIDI 60.
    class Pitch < T::Struct
      extend T::Sig
      include Comparable
      include Common::Value

      const :midi, Integer
      const :fifths, Integer

      NAME = T.let(/\A([A-Ga-g])([#♯b♭]*)(-?\d)\z/, Regexp)

      T::Sig::WithoutRuntime.sig { params(text: String).returns(Pitch) }
      def self.parse(text)
        match = NAME.match(text.strip) or
          raise(
            Error,
            "Can't read the pitch '#{text}'. Use names such as D2 or F#3."
          )

        letter, marks, octave = match[1].to_s, match[2].to_s, match[3].to_i
        natural = Fifths.pitch_class(Fifths.parse(letter))
        new(
          midi: natural + Fifths.accidentals(marks) + OCTAVE * (octave + 1),
          fifths: Fifths.parse(letter + marks)
        )
      end

      T::Sig::WithoutRuntime.sig { params(midi: Integer, signature: Integer).returns(Pitch) }
      def self.at(midi, signature: 0) = new(midi:, fifths: Fifths.nearest(midi % OCTAVE, signature:))

      T::Sig::WithoutRuntime.sig { override.returns(T::Array[T.untyped]) }
      def contents = [midi, fifths]

      # A named interval (:minor_third), an Interval, or a number of semitones.
      T::Sig::WithoutRuntime.sig { params(other: T.any(Integer, Symbol, Interval)).returns(Pitch) }
      def +(other)
        return Pitch.at(midi + other) if other.is_a?(Integer)

        interval = Interval[other]
        Pitch.new(midi: midi + interval.semitones, fifths: fifths + interval.fifths)
      end

      T::Sig::WithoutRuntime.sig { params(other: T.any(Integer, Symbol, Interval)).returns(Pitch) }
      def -(other)
        return Pitch.at(midi - other) if other.is_a?(Integer)

        interval = Interval[other]
        Pitch.new(midi: midi - interval.semitones, fifths: fifths - interval.fifths)
      end

      T::Sig::WithoutRuntime.sig { returns(Integer) }
      def pitch_class = midi % OCTAVE

      T::Sig::WithoutRuntime.sig { params(other: Pitch).returns(Integer) }
      def <=>(other) = midi <=> other.midi

      # B#3 and Cb4 cross the octave line, so the number follows the letter.
      T::Sig::WithoutRuntime.sig { returns(Integer) }
      def octave
        letter = Fifths.pitch_class(Fifths.parse(T.must(Fifths.spell(fifths)[0])))
        ((midi - letter) / OCTAVE.to_f).round - 1
      end

      T::Sig::WithoutRuntime.sig { returns(String) }
      def to_s = "#{Fifths.spell(fifths)}#{octave}"
    end
  end
end
