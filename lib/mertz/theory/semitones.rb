# typed: strict
# frozen_string_literal: true

module Mertz
  module Theory
    # Pitches as MIDI numbers, where only the distance counts and not the spelling. Pitch and
    # Interval are for spelling.
    module Semitones
      extend T::Sig

      SHARPS = T.let(%w[C C# D D# E F F# G G# A A# B].freeze, T::Array[String])
      FLATS = T.let(%w[C Db D Eb E F Gb G Ab A Bb B].freeze, T::Array[String])

      HIGHEST_PITCH = 127

      # Going up a semitone adds seven sharps.
      FIFTHS_IN_SEMITONE = 7
      MOST_FLATS = 5

      module_function

      # A key signature that follows the music, with at most five flats. It counts sharps,
      # or minus flats.
      sig { params(fifths: Integer, by: Integer).returns(Integer) }
      def transposed_key(fifths, by:)
        return fifths if by.zero?

        (fifths + FIFTHS_IN_SEMITONE * by + MOST_FLATS) % OCTAVE - MOST_FLATS
      end

      sig { params(pitch: Integer).returns(String) }
      def note_name(pitch) = "#{SHARPS[pitch % OCTAVE]}#{pitch / OCTAVE - 1}"

      # The octave of a pitch, between two limits, that lies closest to a target.
      sig do
        params(
          pitch: Integer,
          target: T.any(Integer, Float),
          low: Integer,
          high: Integer
        )
          .returns(T.nilable(Integer))
      end
      def nearest(pitch, target:, low:, high:)
        octaves = (low..high).select { |choice| choice % OCTAVE == pitch % OCTAVE }
        octaves.min_by { |octave| (octave - target).abs }
      end

      # Semitone and minor ninth: the intervals that grind.
      sig { params(first: Integer, second: Integer).returns(T::Boolean) }
      def grinds?(first, second) = [SEMITONE, MINOR_NINTH].include?((first - second).abs)

      # Whether two notes would be a semitone apart if they were in the same octave.
      sig { params(first: Integer, second: Integer).returns(T::Boolean) }
      def semitone_apart?(first, second)
        [SEMITONE, OCTAVE - SEMITONE].include?((first - second) % OCTAVE)
      end
    end
  end
end
