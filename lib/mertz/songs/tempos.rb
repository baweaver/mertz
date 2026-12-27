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

      # The changes to print a marker for: sudden ones that last for a measure. A piece with
      # one tempo needs none.
      sig { params(changes: T::Array[Change]).returns(T::Array[Change]) }
      def self.sudden(changes)
        first = changes.first
        return [] if first.nil? || changes.size == 1

        steady = changes.zip(changes.drop(1)).filter_map { |change, following|
          change if following.nil? || following.first - change.first >= BAR
        }
        opening = steady.find { |tick, _| tick < BAR } || first
        jumps = Common::Neighbors.in(changes).select { |one, following|
          ratio = following.last / one.last
          [ratio, 1 / ratio].max >= SUDDEN
        }
        [opening, *(jumps.map(&:last) & steady)].uniq
      end

      # How often a gradual change takes a step.
      STEP = T.let(BEAT / 2, Integer)

      # A gradual change, as many small steps.
      sig do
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
