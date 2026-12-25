# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    # How hard a tab is: each measure by its grips, its speed and the chords the hand has to
    # jump to in a hurry, and then the average of them. It uses the hand-set weights, which
    # stay the same when the fitted ones change.
    class Grade < T::Struct
      extend T::Sig

      # What an average moment costs, and a hard one.
      const :average, Float
      const :hard, Float

      # Onsets a second.
      const :speed, Float

      # Share of onsets with a barre.
      const :barres, Float

      # What jumping between chords costs, per second.
      const :jumps, Float

      # How hard each measure is by itself, however hard that may be.
      const :measures, T::Array[Float]

      LEVELS = T.let(1..10, T::Range[Integer])

      # Times the cost of an average moment.
      AVERAGE = 0.9

      # Times the cost of a hard one.
      HARD_PASSAGE = 0.5

      # A hard moment costs more than this share of them.
      HARD_SHARE = 0.9
      SPEED = 0.55
      BARRES = 3
      JUMPS = 5

      # Past this a measure counts for less and less, so that one awful measure can't decide
      # what a whole piece gets. It keeps measures that are hopeless apart from hard ones.
      BEND = 6.0
      GIVE = 2.0

      # In millimeters, wide enough to grade a chord that no hand could hold.
      ANY_SPAN = 1000

      # 1 (beginner) to 10 (virtuoso).
      sig { returns(Integer) }
      def level = strain.round(half: :even).clamp(LEVELS)

      # The same without rounding, and without a ceiling.
      sig { returns(Float) }
      def strain = measures.sum(0.0) { |load| Grade.bent(load) } / measures.size

      # Grows as it should up to BEND, and slower after that.
      sig { params(load: Float).returns(Float) }
      def self.bent(load)
        load <= BEND ? load : BEND + GIVE * Math.log(1 + (load - BEND) / GIVE)
      end

      sig { params(steps: T::Array[Step], clock: Clock).returns(Grade) }
      def self.for(steps, clock:)
        costs = costs_of(steps, clock:)
        jumps = jumps_of(steps, clock:)
        seconds = [1.0, clock.seconds_at(T.must(steps.last).tick) - clock.seconds_at(T.must(steps.first).tick)].max
        new(
          average: costs.sum(0.0) / costs.size,
          hard: hardest(costs),
          speed: steps.size / seconds,
          barres: barres_in(steps),
          jumps: jumps.sum(0.0) / seconds,
          measures: loads(steps, costs:, jumps:, clock:)
        )
      end

      # How hard each stretch as long as a measure of 4/4 is.
      sig do
        params(
          steps: T::Array[Step],
          costs: T::Array[Float],
          jumps: T::Array[Float],
          clock: Clock
        )
          .returns(T::Array[Float])
      end
      def self.loads(steps, costs:, jumps:, clock:)
        moments = steps.zip(costs, jumps).group_by { |step, _, _| step.tick / BAR }
        moments.map do |bar, inside|
          seconds = clock.seconds_at((bar + 1) * BAR) - clock.seconds_at(bar * BAR)
          own = inside.map { |_, cost, _| T.must(cost) }
          load = AVERAGE * own.sum / own.size + HARD_PASSAGE * hardest(own)
          load += SPEED * inside.size / seconds
          load += BARRES * barres_in(inside.map(&:first))
          load + JUMPS * inside.sum { |_, _, jump| T.must(jump) } / seconds
        end
      end

      # What most of the moments cost at most.
      sig { params(costs: T::Array[Float]).returns(Float) }
      def self.hardest(costs) = T.must(costs.sort[(HARD_SHARE * (costs.size - 1)).to_i])

      # The share that needs a barre.
      sig { params(steps: T::Array[Step]).returns(Float) }
      def self.barres_in(steps) = steps.count { |step| step.shape.barre.positive? }.fdiv(steps.size)

      # What the jump to each moment costs. Open strings give the hand time to move, so a
      # moment with nothing fretted costs nothing and the hand stays where it was.
      sig { params(steps: T::Array[Step], clock: Clock).returns(T::Array[Float]) }
      def self.jumps_of(steps, clock:)
        yardstick = Hand.yardstick
        hand = T.let(nil, T.nilable(Integer))
        before = T.let(0.0, Float)
        steps.map do |step|
          next 0.0 unless step.shape.hand

          now = clock.seconds_at(step.tick)
          from = hand
          shape = T.must(yardstick.finger(step.shape.places, max_span: ANY_SPAN))
          hand = T.must(yardstick.move(from, shape:).first)
          cost = from ? yardstick.chord_jump(from:, to: hand, shape:, seconds: now - before) : 0.0
          before = now
          cost
        end
      end

      # What each moment costs, coming from the one before.
      sig { params(steps: T::Array[Step], clock: Clock).returns(T::Array[Float]) }
      def self.costs_of(steps, clock:)
        yardstick = Hand.yardstick
        from = T.let(nil, T.nilable(Hand::Shape))
        hand = T.let(nil, T.nilable(Integer))
        before = T.let(nil, T.nilable(Float))
        steps.map do |step|
          now = clock.seconds_at(step.tick)
          gap = before ? now - before : Solver::LONG_AGO
          to = T.must(yardstick.finger(step.shape.places, max_span: ANY_SPAN))
          move, hand = yardstick.transition(from:, hand:, to:, gap:)
          from = to
          before = now
          to.cost + move
        end
      end
    end
  end
end
