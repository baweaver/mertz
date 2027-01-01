# typed: strict
# frozen_string_literal: true

module Mertz
  module Songs
    # Turns ticks into seconds, following the tempo changes in a piece.
    class Clock
      extend T::Sig

      SECONDS_IN_MINUTE = 60

      # tempos are [tick, beats per minute], in order.
      T::Sig::WithoutRuntime.sig { params(tempos: T::Array[Tempos::Change]).void }
      def initialize(tempos)
        @tempos = tempos
        @known = T.let({}, T::Hash[Integer, Float])
      end

      T::Sig::WithoutRuntime.sig { returns(T::Array[Tempos::Change]) }
      attr_reader :tempos

      T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(Float) }
      def seconds_at(tick) = @known[tick] ||= count(tick)

      # The beats per minute at a tick.
      T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(Float) }
      def bpm_at(tick) = T.must(@tempos.reverse.find { |at, _| at <= tick } || @tempos.first).last

      private

      T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(Float) }
      def count(tick)
        total = T.let(0.0, Float)
        last = T.let(0.0, Float)
        speed = T.must(@tempos.first).last
        @tempos.take_while { |at, _| at < tick }.each do |at, following|
          total += (at - last).fdiv(BEAT) * SECONDS_IN_MINUTE / speed
          last = at.to_f
          speed = following
        end

        total + (tick - last).fdiv(BEAT) * SECONDS_IN_MINUTE / speed
      end
    end
  end
end
