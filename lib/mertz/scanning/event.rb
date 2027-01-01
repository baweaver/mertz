# typed: strict
# frozen_string_literal: true

module Mertz
  module Scanning
    # What holds from one bar to the next on a staff until something else is printed.
    class Setting < T::Struct
      extend T::Sig

      FOUR = T.let([4, 4].freeze, T::Array[Integer])

      const :key, Integer, default: 0
      const :clef, String, default: "G2"
      const :meter, T::Array[Integer], default: FOUR

      # Quarter notes in a bar.
      T::Sig::WithoutRuntime.sig { returns(Rational) }
      def length = Rational(4 * T.must(meter.first), T.must(meter.last))
    end

    # A note or a rest in a bar.
    class Event < T::Struct
      extend T::Sig

      STEPS = "CDEFGAB"

      const :mark, Mark
      const :reading, Reading

      # Which white key it is, counted from the lowest C, and the semitones that an accidental or the key adds.
      const :key, Integer, default: 0
      prop :alteration, Integer, default: 0

      # Quarter notes from the start of the bar.
      prop :start, Rational, default: 0r
      prop :tuplet, T.nilable(T::Array[Integer])

      # The notes that are struck with it, for the first of a chord.
      const :members, T::Array[Event], factory: -> { [] }

      # Whether it is held over to the next note, and whether it is what the last one was held over to.
      prop :tied, T::Boolean, default: false
      prop :continues, T::Boolean, default: false

      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def note? = reading.family == "note"

      T::Sig::WithoutRuntime.sig { returns(Float) }
      def x = mark.x

      T::Sig::WithoutRuntime.sig { returns(String) }
      def step = T.must(STEPS[key % STEPS.size])

      T::Sig::WithoutRuntime.sig { returns(Integer) }
      def octave = key / STEPS.size

      # Quarter notes that it lasts, as part of a tuplet or not.
      T::Sig::WithoutRuntime.sig { params(tuplet: T.nilable(T::Array[Integer])).returns(Rational) }
      def length(tuplet = self.tuplet())
        plain = Vocabulary::LENGTHS.fetch(reading.kind, 1r) * (2 - Rational(1, 1 << reading.dots))
        tuplet ? plain * Rational(T.must(tuplet.last), T.must(tuplet.first)) : plain
      end

      T::Sig::WithoutRuntime.sig { returns(Rational) }
      def finish = start + length

      # It and all that is struck with it.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Event]) }
      def chord = [self, *members]
    end
  end
end
