# typed: strict
# frozen_string_literal: true

module Mertz
  module Guitar
    # What it costs to go from one grip to the next. A finger that stays where it is costs
    # nothing, one that slides along its string can guide the others, and the ones that have to
    # come off and land somewhere else together are what makes a change hard.
    module ChordChanges
      extend T::Sig

      # Finger => string and fret.
      Grip = T.type_alias { T::Hash[Integer, [Integer, Integer]] }

      # For each finger after the first that has to jump, and as much again when there are only
      # HURRY seconds for it.
      JUMP = 1.0
      HURRIED = 0.5
      HURRY = 0.5
      SHORTEST = 0.1

      # What each moment costs. Only the first one of a new grip costs anything.
      T::Sig::WithoutRuntime.sig { params(steps: T::Array[Step], clock: Songs::Clock).returns(T::Array[Float]) }
      def self.costs(steps, clock:)
        runs = Patterns.grips(steps)
        found = T.let({}, T::Hash[Integer, Float])
        Common::Neighbors.in(runs).each do |before, after|
          left, landing = T.must(before.last), T.must(after.first)
          seconds = clock.seconds_at(landing.tick) - clock.seconds_at(left.tick)
          found[landing.tick] = cost(jumps(grip(before), grip(after)), seconds:)
        end

        steps.map { |step| found.fetch(step.tick, 0.0) }
      end

      T::Sig::WithoutRuntime.sig { params(fingers: Integer, seconds: Float).returns(Float) }
      def self.cost(fingers, seconds:)
        fingers * (JUMP + HURRIED * HURRY / [seconds, SHORTEST].max)
      end

      # Everything that a run of steps holds.
      T::Sig::WithoutRuntime.sig { params(steps: T::Array[Step]).returns(Grip) }
      def self.grip(steps)
        places = steps.flat_map { |step| step.shape.places }.uniq { |place| place[1] }.sort
        shape = Hand.yardstick.finger(places) or return {}
        fretted = places.select { |_, _, fret| fret.positive? }
        fretted.to_h { |_, string, fret| [shape.fingers.fetch(string), [string, fret]] }
      end

      # How many fingers have to jump after the first. One by itself is a move, and not a change
      # of chord.
      T::Sig::WithoutRuntime.sig { params(held: Grip, wanted: Grip).returns(Integer) }
      def self.jumps(held, wanted)
        return 0 if held.empty?

        jumping = wanted.count { |finger, (string, _)| held[finger]&.first != string }
        [jumping - 1, 0].max
      end
    end
  end
end
