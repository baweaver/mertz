# typed: strict
# frozen_string_literal: true

module Mertz
  module Songs
    # Where the beats of a song are, and which grid the notes of each one are on. A beat is a quarter note
    # here, whatever the meter.
    class Grids < T::Struct
      extend T::Sig

      # The tick where one of them starts. After a pickup of an eighth that isn't 0.
      const :origin, Integer, default: 0

      # Beat => ticks between two lines of its grid.
      const :found, T::Hash[Integer, Integer], default: {}

      # The number of the beat that a moment is in. early is how many ticks a note may come before its beat.
      T::Sig::WithoutRuntime.sig { params(tick: Midi::Tick, early: Float).returns(Integer) }
      def beat_at(tick, early: 0.0) = ((tick - origin + early) / BEAT).floor

      T::Sig::WithoutRuntime.sig { params(beat: Integer).returns(Integer) }
      def start_of(beat) = origin + beat * BEAT

      # Whether a beat starts there.
      T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(T::Boolean) }
      def on_beat?(tick) = ((tick - origin) % BEAT).zero?

      T::Sig::WithoutRuntime.sig { params(beat: Integer).returns(T::Boolean) }
      def triplets?(beat) = found[beat] == Midi::TRIPLET_GRID

      # The same with other grids for some of the beats.
      T::Sig::WithoutRuntime.sig { params(others: T::Hash[Integer, Integer]).returns(Grids) }
      def merge(others) = Grids.new(origin:, found: found.merge(others))
    end
  end
end
