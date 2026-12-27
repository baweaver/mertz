# typed: strict
# frozen_string_literal: true

module Mertz
  module Theory
    # A note name without an octave, such as Eb. Two spellings of one sound are
    # different note names: compare them with enharmonic?.
    class PitchClass < T::Struct
      extend T::Sig
      include Common::Value

      const :fifths, Integer

      # F to B on the line of fifths.
      NATURALS = T.let(-1..5, T::Range[Integer])

      # Steps on the line of fifths to another name for the same sound.
      ENHARMONIC = 12

      sig { params(value: T.any(String, Symbol, Pitch, PitchClass)).returns(PitchClass) }
      def self.[](value)
        case value
        when PitchClass
          value
        when Pitch
          new(fifths: value.fifths)
        else
          new(fifths: Fifths.parse(value.to_s))
        end
      end

      sig { override.returns(T::Array[T.untyped]) }
      def contents = [fifths]

      # A named interval keeps the spelling right. A number of semitones can't, so it
      # gets the plainest one.
      sig { params(other: T.any(Integer, Symbol, Interval)).returns(PitchClass) }
      def +(other)
        if other.is_a?(Integer)
          return PitchClass.new(fifths: Fifths.nearest((number + other) % OCTAVE))
        end

        PitchClass.new(fifths: fifths + Interval[other].fifths)
      end

      sig { params(other: T.any(Integer, Symbol, Interval)).returns(PitchClass) }
      def -(other)
        return self + -other if other.is_a?(Integer)

        PitchClass.new(fifths: fifths - Interval[other].fifths)
      end

      sig { returns(Integer) }
      def number = Fifths.pitch_class(fifths)

      sig { returns(T::Boolean) }
      def natural? = NATURALS.cover?(fifths)

      sig { returns(T::Boolean) }
      def sharp? = fifths > NATURALS.end

      sig { returns(T::Boolean) }
      def flat? = fifths < NATURALS.begin

      sig { params(other: T.any(String, Symbol, Pitch, PitchClass)).returns(T::Boolean) }
      def enharmonic?(other) = number == PitchClass[other].number

      # The other common spelling: F# for Gb, and the reverse. Naturals stay put.
      sig { returns(PitchClass) }
      def enharmonic
        return self if natural?

        PitchClass.new(fifths: sharp? ? fifths - ENHARMONIC : fifths + ENHARMONIC)
      end

      sig { params(octave: Integer).returns(Pitch) }
      def at(octave) = Pitch.parse("#{self}#{octave}")

      sig { returns(String) }
      def to_s = Fifths.spell(fifths)
    end
  end
end
