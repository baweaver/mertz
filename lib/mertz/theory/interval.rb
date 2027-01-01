# typed: strict
# frozen_string_literal: true

module Mertz
  module Theory
    # A distance in semitones and in steps on the line of fifths. The second number
    # is what tells an augmented fourth from a diminished fifth: both are six
    # semitones, but C to F# is six steps sharpward and C to Gb six steps flatward.
    class Interval < T::Struct
      extend T::Sig

      const :name, Symbol
      const :semitones, Integer
      const :fifths, Integer

      ALL = T.let(
        [
          new(name: :unison, semitones: 0, fifths: 0),
          new(name: :minor_second, semitones: 1, fifths: -5),
          new(name: :major_second, semitones: 2, fifths: 2),
          new(name: :minor_third, semitones: 3, fifths: -3),
          new(name: :major_third, semitones: 4, fifths: 4),
          new(name: :perfect_fourth, semitones: 5, fifths: -1),
          new(name: :augmented_fourth, semitones: 6, fifths: 6),
          new(name: :diminished_fifth, semitones: 6, fifths: -6),
          new(name: :perfect_fifth, semitones: 7, fifths: 1),
          new(name: :augmented_fifth, semitones: 8, fifths: 8),
          new(name: :minor_sixth, semitones: 8, fifths: -4),
          new(name: :major_sixth, semitones: 9, fifths: 3),
          new(name: :diminished_seventh, semitones: 9, fifths: -9),
          new(name: :minor_seventh, semitones: 10, fifths: -2),
          new(name: :major_seventh, semitones: 11, fifths: 5),
          new(name: :octave, semitones: 12, fifths: 0)
        ].freeze,
        T::Array[Interval]
      )

      ALIASES = T.let(
        {tonic: :unison, tritone: :augmented_fourth, flat_fifth: :diminished_fifth}.freeze,
        T::Hash[Symbol, Symbol]
      )

      T::Sig::WithoutRuntime.sig { params(name: T.any(Symbol, Interval)).returns(Interval) }
      def self.[](name)
        return name if name.is_a?(Interval)

        wanted = ALIASES.fetch(name, name)
        ALL.find { |interval|
          interval.name == wanted
        } or
          raise(Error, "Don't know the interval '#{name}'")
      end

      T::Sig::WithoutRuntime.sig { returns(String) }
      def to_s = name.to_s.tr("_", " ")
    end
  end
end
