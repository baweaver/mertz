# typed: strict
# frozen_string_literal: true

module Mertz
  module Scanning
    # How likely the second model finds each answer, where it doesn't have to be the likeliest that is taken.
    class Chances < T::Struct
      extend T::Sig

      # Of each tuplet and each meter of the vocabulary.
      const :tuplets, T::Array[Float]
      const :meters, T::Array[Float]

      # That it starts on each quarter note of the bar, and on each 48th after that.
      const :beats, T::Array[Float]
      const :parts, T::Array[Float]

      # Of the alteration that is the likeliest.
      const :alteration, Float

      # How sure it is when it starts.
      T::Sig::WithoutRuntime.sig { returns(Float) }
      def start = T.must(beats.max) * T.must(parts.max)
    end

    # What a bar begins with, or nil for what only goes on. The second model says it about bars.
    class Opening < T::Struct
      const :key, T.nilable(Integer)
      const :clef, T.nilable(String)
      const :meter, T.nilable(T::Array[Integer])
    end

    # What the second model says about a sign, now that it has seen the others around it.
    class Reading < T::Struct
      extend T::Sig

      # Whether there is a sign at all.
      const :odds, Float

      # What it is after all.
      const :name, String
      const :chances, Chances

      # For a note or a rest. The place counts lines and spaces from the middle line of the staff.
      const :dots, Integer
      const :place, Integer
      const :voice, Integer
      const :tuplet, T.nilable(T::Array[Integer])

      # For a note.
      const :alteration, T.any(Symbol, Integer)
      const :grace, T::Boolean

      # Whether it is struck with a note before it, and held over to one after it.
      const :chord, T::Boolean
      const :tied, T::Boolean

      # For a bar.
      const :opening, Opening

      T::Sig::WithoutRuntime.sig { returns(String) }
      def family = Vocabulary.family(name)

      T::Sig::WithoutRuntime.sig { returns(String) }
      def kind = Vocabulary.kind(name)

      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def real? = odds >= 0.5
    end
  end
end
