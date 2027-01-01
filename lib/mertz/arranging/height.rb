# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    # How high music lies that is played as it is written, and where it would fit better.
    #
    # Music for guitar fits where it is, and its key was chosen for the open strings, so it stays there. A part for a
    # cello or one hand of a pianist may lie half below the lowest string. Then its notes go up an octave one by one, and
    # its line is torn. It is better off as a whole in another octave or key.
    class Height
      extend T::Sig

      # The share of the notes that may be left out or go to another octave, and of the moments that may be past the neck joint.
      # Of 122 guitar pieces none has more than 0.076 of the one and 0.05 of the other.
      MOST = 0.1

      # Another height has to have at most this share of that.
      WORTH = 0.5

      # How far it may go, in semitones.
      SHIFTS = T.let((-2 * OCTAVE..2 * OCTAVE), T::Range[Integer])

      T::Sig::WithoutRuntime.sig { params(song: Songs::Midi::Song).void }
      def initialize(song)
        @song = song
        @pitches = T.let(song.notes.map(&:last), T::Array[Integer])
      end

      # Whether a tab of it lies well enough.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T::Boolean) }
      def self.fits?(tab) = misplaced(tab) <= MOST

      # Whether one tab has much less that is out of place than another.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, other: Tabs::Tab).returns(T::Boolean) }
      def self.better?(tab, other) = misplaced(tab) <= WORTH * misplaced(other)

      # The share of a tab that isn't where it was written, or past the neck joint.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(Float) }
      def self.misplaced(tab)
        result = tab.result
        away = result.dropped.size + result.moved + result.octaved.values.sum
        [away.fdiv(tab.note_count), Comparison.high(tab)].max
      end

      # The semitones up that leave the fewest notes off the strings and the neck. Between equals its own key comes first, then
      # one with open strings, and then what is nearest to where it is now.
      T::Sig::WithoutRuntime.sig { params(tuning: String, now: Integer).returns(Integer) }
      def best(tuning:, now:)
        lowest = T.must(Guitar::Fretboard.parse_tuning(tuning).first)
        inside = (lowest..Guitar::HIGH_E + Guitar::NECK_JOINT)
        T.must(
          SHIFTS.min_by { |shift|
            [
              @pitches.count { |pitch| !inside.cover?(pitch + shift) },
              (shift % OCTAVE).zero? ? 0 : 1,
              Solo::Reducer::HOMES.include?((@song.home + shift) % OCTAVE) ? 0 : 1,
              (shift - now).abs
            ]
          }
        )
      end
    end
  end
end
