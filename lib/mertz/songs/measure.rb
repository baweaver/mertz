# typed: strict
# frozen_string_literal: true

module Mertz
  module Songs
    # A measure in ticks. number is what gets printed, 0 for a pickup.
    class Measure < T::Struct
      extend T::Sig

      # Eighth notes, and how many of them go together.
      COMPOUND = 8
      THREES = 3

      # In ticks. No music goes on for this long, but a damaged file can say so.
      LONGEST = T.let(100_000 * BEAT, Integer)

      const :number, Integer
      const :start, Integer
      const :stop, Integer
      const :beats, Integer
      const :beat_type, Integer

      # Every measure up to a tick. MIDI doesn't mark a pickup, so its length has to
      # be given. meters are [tick, beats, beat type], in order.
      T::Sig::WithoutRuntime.sig do
        params(
          meters: T::Array[[Integer, Integer, Integer]],
          finish: Integer,
          pickup: Integer
        )
          .returns(
            T::Array[Measure]
          )
      end
      def self.count(meters, finish:, pickup: 0)
        measures = T.let([], T::Array[Measure])
        start = 0
        while start < finish || measures.empty?
          _, beats, beat_type = meters.reverse_each.find { |tick, _, _| tick <= start } ||
            Midi::DEFAULT_METER
          opening = measures.empty? && pickup.positive?
          stop = start + (opening ? pickup : BAR * beats / beat_type)
          number = pickup.positive? ? measures.size : measures.size + 1
          measures << new(number:, start:, stop:, beats:, beat_type:)
          start = stop
        end

        measures
      end

      # Whether a measure of so many beats lasts at all. In a damaged file it may not.
      T::Sig::WithoutRuntime.sig { params(beats: Integer, beat_type: Integer).returns(T::Boolean) }
      def self.possible?(beats, beat_type) = beat_type.positive? && (BAR * beats / beat_type).positive?

      # The one that a tick is in, or the last.
      T::Sig::WithoutRuntime.sig { params(measures: T::Array[Measure], tick: Integer).returns(Measure) }
      def self.at(measures, tick:) = T.must(measures.bsearch { |measure| measure.stop > tick } || measures.last)

      T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(T::Boolean) }
      def include?(tick) = tick >= start && tick < stop

      T::Sig::WithoutRuntime.sig { returns([Integer, Integer]) }
      def meter = [beats, beat_type]

      T::Sig::WithoutRuntime.sig { returns(Integer) }
      def length = stop - start

      # Ticks in a beat: a quarter note, or a dotted one where eighths go in threes, as in 6/8.
      T::Sig::WithoutRuntime.sig { params(beats: Integer, beat_type: Integer).returns(Integer) }
      def self.beat_in(beats, beat_type) = beat_type == COMPOUND && (beats % THREES).zero? ? THREES * EIGHTH : BEAT

      T::Sig::WithoutRuntime.sig { returns(Integer) }
      def beat = Measure.beat_in(beats, beat_type)

      # The ticks from its start to each of its beats.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
      def beat_places = (0...length).step(beat).to_a

      # Whether a tick is on one of its beats.
      T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(T::Boolean) }
      def on_beat?(tick) = into_beat(tick).zero?

      # Whether a tick is on its first beat, or on the one in the middle if there is one.
      T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(T::Boolean) }
      def on_strong_beat?(tick) = on_beat?(tick) && [0, length].include?((tick - start) * 2)

      # How many ticks ago the beat started that a tick is in.
      T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(Integer) }
      def into_beat(tick) = (tick - start) % beat
    end
  end
end
