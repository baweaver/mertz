# typed: strict
# frozen_string_literal: true

module Mertz
  module Songs
    # How fast a piece goes, and where that changes.
    module Tempos
      extend T::Sig

      # A tick, and the beats per minute from there on.
      Change = T.type_alias { [T.any(Integer, Float), Float] }

      # A step smaller than this is part of a gradual change, and gets no marker.
      SUDDEN = 1.05

      # A tempo that a gradual change ends at has to stay for this long to get one.
      SETTLED = T.let(2 * BAR, Integer)

      # The changes to print a marker for: sudden ones that last for a measure, and those that a gradual change ends at.
      # A piece with one tempo needs none.
      T::Sig::WithoutRuntime.sig { params(changes: T::Array[Change]).returns(T::Array[Change]) }
      def self.sudden(changes)
        first = changes.first
        return [] if first.nil? || changes.size == 1

        steady = changes.zip(changes.drop(1)).filter_map { |change, following|
          change if following.nil? || following.first - change.first >= BAR
        }
        opening = steady.find { |tick, _| tick < BAR } || first
        [opening, *(jumps(changes) & steady), *settled(changes)].uniq.sort_by(&:first)
      end

      # What a sudden change leads to.
      T::Sig::WithoutRuntime.sig { params(changes: T::Array[Change]).returns(T::Array[Change]) }
      def self.jumps(changes)
        Common::Neighbors.in(changes).select { |one, following| heard?(one.last, following.last) }.map(&:last)
      end

      private_class_method(:jumps)

      T::Sig::WithoutRuntime.sig { params(one: Float, other: Float).returns(T::Boolean) }
      def self.heard?(one, other) = [one / other, other / one].max >= SUDDEN
      private_class_method(:heard?)

      # Where a gradual change ends, and the tempo stays. A piece that ends slower has no new tempo there.
      T::Sig::WithoutRuntime.sig { params(changes: T::Array[Change]).returns(T::Array[Change]) }
      def self.settled(changes)
        shown = T.must(changes.first).last
        changes.zip(changes.drop(1)).filter_map do |change, following|
          stays = following ? following.first - change.first >= SETTLED : change.last > shown
          next unless stays && heard?(change.last, shown)

          shown = change.last
          change
        end
      end

      private_class_method(:settled)

      # How often a gradual change takes a step.
      STEP = T.let(BEAT / 2, Integer)

      # A gradual change, as many small steps.
      T::Sig::WithoutRuntime.sig do
        params(start: Integer, stop: Integer, from: Float, to: Float).returns(T::Array[Change])
      end
      def self.gradual(start:, stop:, from:, to:)
        steps = [(stop - start) / STEP, 1].max
        Array.new(steps + 1) { |step|
          [start + step * STEP, from + (to - from) * step.fdiv(steps)]
        }
      end
    end
  end
end
