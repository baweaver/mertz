# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    # How hard a tab is, from its hard passages, its speed, and the chords the hand has
    # to jump to in a hurry. It uses the hand-set
    # weights, which stay the same when the fitted ones change.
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

      # A burst is over before it tires the hand, so a jump only counts in full if there are
      # jumps in this many of the seconds around it.
      TIRING = 4

      # How many seconds before and after a jump are around it.
      AROUND = 4

      # In millimeters, wide enough to grade a chord that no hand could hold.
      ANY_SPAN = 1000

      # 1 (beginner) to 10 (virtuoso).
      sig { returns(Integer) }
      def level = strain.round(half: :even).clamp(LEVELS)

      # The same without the ceiling, since 10 says nothing about how far past it a
      # piece goes.
      sig { returns(Float) }
      def strain
        total = AVERAGE * average
        total += HARD_PASSAGE * hard
        total += SPEED * speed
        total += BARRES * barres
        total + JUMPS * jumps
      end

      sig { params(steps: T::Array[Step], clock: Clock).returns(Grade) }
      def self.for(steps, clock:)
        costs = costs_of(steps, clock:).sort
        times = steps.map { |step| clock.seconds_at(step.tick) }
        seconds = [1.0, T.must(times.last) - T.must(times.first)].max
        new(
          average: costs.sum(0.0) / costs.size,
          hard: T.must(costs[(HARD_SHARE * (costs.size - 1)).to_i]),
          speed: times.size / seconds,
          barres: steps.count { |step| step.shape.barre.positive? }.fdiv(costs.size),
          jumps: jumps_in(steps, clock:) / seconds
        )
      end

      # What the jumps between chords cost altogether, with less for those in a short burst.
      sig { params(steps: T::Array[Step], clock: Clock).returns(Float) }
      def self.jumps_in(steps, clock:)
        jumps = jumps_of(steps, clock:).select { |_, cost| cost.positive? }
        busy = jumps.map { |time, _| time.floor }.uniq
        jumps.sum(0.0) do |time, cost|
          around = busy.count { |second| (second - time.floor).abs <= AROUND }
          cost * [around.fdiv(TIRING), 1.0].min
        end
      end

      # When each chord is played, and what the jump to it costs. Open strings give the hand
      # time to move, so only fretted moments count.
      sig { params(steps: T::Array[Step], clock: Clock).returns(T::Array[[Float, Float]]) }
      def self.jumps_of(steps, clock:)
        yardstick = Hand.yardstick
        hand = T.let(nil, T.nilable(Integer))
        before = T.let(0.0, Float)
        steps.select { |step| step.shape.hand }.map do |step|
          now = clock.seconds_at(step.tick)
          from = hand
          shape = T.must(yardstick.finger(step.shape.places, max_span: ANY_SPAN))
          hand = T.must(yardstick.move(from, shape:).first)
          cost = from ? yardstick.chord_jump(from:, to: hand, shape:, seconds: now - before) : 0.0
          before = now
          [now, cost]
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
