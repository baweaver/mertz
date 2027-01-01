# typed: strict
# frozen_string_literal: true

module Mertz
  module Tabs
    # When each moment sounds if a person plays: in time, but slower toward the last note, as a runner does who stops.
    # How the tempo falls is the model of Friberg and Sundberg: braking with constant power, it goes with the cube root of
    # the way that is left. How far it falls and for how long is a matter of taste.
    # https://doi.org/10.1121/1.426687
    class Pace
      extend T::Sig

      # The last tempo, as a share of what it was.
      SLOWEST = 0.75

      # The root by which it falls, and how far down that brings what is under the root.
      ROOT = 3
      BRAKED = T.let(1 - SLOWEST ** ROOT, Float)

      # A piece that changes its tempo by itself in the last measures needs no help, and one that is no longer than
      # that has no ending.
      ENDING = 4

      # tabs are played together.
      T::Sig::WithoutRuntime.sig { params(tabs: T::Array[Tab]).void }
      def initialize(tabs)
        tab = T.must(tabs.first)
        @clock = T.let(tab.clock, Songs::Clock)
        last = tabs.flat_map(&:steps).map(&:tick).max || 0
        index = tab.measures.index { |measure| measure.include?(last) } || 0
        # The first and the last second of what slows down.
        @span = T.let(nil, T.nilable([Float, Float]))
        return if index < ENDING || changes?(tab, since: T.must(tab.measures[index - ENDING]).start)

        from = last - T.must(tab.measures[index]).length
        @span = [@clock.seconds_at(from), @clock.seconds_at(last)]
      end

      T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(Float) }
      def seconds_at(tick)
        strict = @clock.seconds_at(tick)
        from, to = @span
        return strict if from.nil? || to.nil? || strict <= from

        whole = to - from
        from + whole * braked([(strict - from) / whole, 1.0].min) + [strict - to, 0.0].max / SLOWEST
      end

      private

      # How long a share of the way takes, next to the time that all of it takes without braking: the sum of 1 / tempo.
      T::Sig::WithoutRuntime.sig { params(share: Float).returns(Float) }
      def braked(share)
        power = (ROOT - 1).fdiv(ROOT)
        (1 - (1 - BRAKED * share) ** power) / (power * BRAKED)
      end

      T::Sig::WithoutRuntime.sig { params(tab: Tab, since: Integer).returns(T::Boolean) }
      def changes?(tab, since:) = tab.clock.tempos.any? { |tick, _| tick > since }
    end
  end
end
