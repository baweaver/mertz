# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    # A measure in ticks. number is what gets printed, 0 for a pickup.
    class Measure < T::Struct
      extend T::Sig

      const :number, Integer
      const :start, Integer
      const :stop, Integer
      const :beats, Integer
      const :beat_type, Integer

      # Every measure up to a tick. MIDI doesn't mark a pickup, so its length has to
      # be given. meters are [tick, beats, beat type], in order.
      sig do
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

      sig { params(tick: Integer).returns(T::Boolean) }
      def include?(tick) = tick >= start && tick < stop

      sig { returns([Integer, Integer]) }
      def meter = [beats, beat_type]

      sig { returns(Integer) }
      def length = stop - start
    end
  end
end
