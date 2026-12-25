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

      # What the jumps between chords cost altogether. Open strings give the hand time
      # to move, so only fretted moments count.
      sig { params(steps: T::Array[Step], clock: Clock).returns(Float) }
      def self.jumps_in(steps, clock:)
        yardstick = Hand.yardstick
        fretted = steps.select { |step| step.shape.hand }
        hand = T.let(nil, T.nilable(Integer))
        costs = fretted.each_with_index.map do |step, index|
          before = hand
          shape = T.must(yardstick.finger(step.shape.places, max_span: ANY_SPAN))
          hand = T.must(yardstick.move(before, shape:).first)
          next 0.0 unless before

          previous = T.must(fretted[index - 1])
          seconds = clock.seconds_at(step.tick) - clock.seconds_at(previous.tick)
          yardstick.chord_jump(from: before, to: hand, shape:, seconds:)
        end

        costs.sum(0.0)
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
