# typed: strict
# frozen_string_literal: true

module Mertz
  module Grading
    # How hard a tab is: each measure by its grips, its speed and the chords the hand has to
    # jump to in a hurry, and then the average of them. Its weights are
    # tuned to pieces that people have graded, and don't change how a tab is fingered.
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
      AVERAGE = 1.2

      # What plucking counts for beside the fretting hand.
      PLUCKING = 0.5

      # Times the cost of a hard one.
      HARD_PASSAGE = 0.332

      # A hard moment costs more than this share of them.
      HARD_SHARE = 0.9
      SPEED = 0.366

      # What a moment counts for in the speed when it only goes on with an arpeggio or a scale.
      FLOWING = 0.5
      BARRES = 2.0
      JUMPS = 3.32

      # Past this a measure counts for less and less, so that one awful measure can't decide
      # what a whole piece gets. It keeps measures that are hopeless apart from hard ones.
      BEND = 4.0
      GIVE = 1.33

      # In millimeters, wide enough to grade a chord that no hand could hold.
      ANY_SPAN = 1000

      # 1 (beginner) to 10 (virtuoso).
      T::Sig::WithoutRuntime.sig { returns(Integer) }
      def level = strain.round(half: :even).clamp(LEVELS)

      # The same without rounding, and without a ceiling.
      T::Sig::WithoutRuntime.sig { returns(Float) }
      def strain = measures.sum(0.0) { |load| Grade.bent(load) } / measures.size

      # Grows as it should up to BEND, and slower after that.
      T::Sig::WithoutRuntime.sig { params(load: Float).returns(Float) }
      def self.bent(load)
        load <= BEND ? load : BEND + GIVE * Math.log(1 + (load - BEND) / GIVE)
      end

      # A slurred note spares the plucking hand a stroke, and nothing else.
      T::Sig::WithoutRuntime.sig {
        params(steps: T::Array[Guitar::Step], clock: Songs::Clock, slurs: T::Set[Strike]).returns(Grade)
      }
      def self.for(steps, clock:, slurs: Set.new)
        costs = costs_of(steps, clock:)
          .zip(Guitar::ChordChanges.costs(steps, clock:), plucking(steps, clock:, slurs:))
          .map { |cost, change, pluck| cost + T.must(change) + T.must(pluck) }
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
      T::Sig::WithoutRuntime.sig do
        params(
          steps: T::Array[Guitar::Step],
          costs: T::Array[Float],
          jumps: T::Array[Float],
          clock: Songs::Clock
        )
          .returns(T::Array[Float])
      end
      def self.loads(steps, costs:, jumps:, clock:)
        repeated = repeated(steps, clock:)
        flowing = Guitar::Patterns.flowing(steps) - repeated
        moments = steps.zip(costs, jumps).group_by { |step, _, _| step.tick / BAR }
        moments.map do |bar, inside|
          seconds = clock.seconds_at((bar + 1) * BAR) - clock.seconds_at(bar * BAR)
          own = own_costs(inside, repeated:)
          load = AVERAGE * own.sum / own.size + HARD_PASSAGE * hardest(own)
          load += SPEED * inside.sum { |step, _, _| flowing.include?(step) ? FLOWING : 1.0 } / seconds
          load += BARRES * barres_in(inside.map(&:first))
          load + JUMPS * inside.sum { |_, _, jump| T.must(jump) } / seconds
        end
      end

      # The strokes that a finger repeats in tremolo.
      T::Sig::WithoutRuntime.sig {
        params(steps: T::Array[Guitar::Step], clock: Songs::Clock).returns(T::Set[Guitar::Step])
      }
      def self.repeated(steps, clock:)
        found = T.let(Set.new.compare_by_identity, T::Set[Guitar::Step])
        found.merge(Guitar::Patterns.tremolo(steps, clock:).flat_map { |group| group.drop(1) })
      end

      # What moments cost by themselves. Strokes of tremolo are quick work, and don't make the
      # rest any easier.
      T::Sig::WithoutRuntime.sig do
        params(inside: T::Array[[Guitar::Step, T.nilable(Float), T.nilable(Float)]], repeated: T::Set[Guitar::Step])
          .returns(T::Array[Float])
      end
      def self.own_costs(inside, repeated:)
        struck = inside.reject { |step, _, _| repeated.include?(step) }
        (struck.empty? ? inside : struck).map { |_, cost, _| T.must(cost) }
      end

      T::Sig::WithoutRuntime.sig {
        params(steps: T::Array[Guitar::Step], clock: Songs::Clock, slurs: T::Set[Strike]).returns(T::Array[Float])
      }
      def self.plucking(steps, clock:, slurs:)
        Guitar::Plucking.new.call(steps, clock:, slurs:).map { |pluck| PLUCKING * pluck.cost }
      end

      # What most of the moments cost at most.
      T::Sig::WithoutRuntime.sig { params(costs: T::Array[Float]).returns(Float) }
      def self.hardest(costs) = T.must(costs.sort[(HARD_SHARE * (costs.size - 1)).to_i])

      # The share that needs a barre.
      T::Sig::WithoutRuntime.sig { params(steps: T::Array[Guitar::Step]).returns(Float) }
      def self.barres_in(steps) = steps.count { |step| step.shape.barre.positive? }.fdiv(steps.size)

      # What the jump to each moment costs. Open strings give the hand time to move, so a
      # moment with nothing fretted costs nothing and the hand stays where it was.
      T::Sig::WithoutRuntime.sig {
        params(steps: T::Array[Guitar::Step], clock: Songs::Clock).returns(T::Array[Float])
      }
      def self.jumps_of(steps, clock:)
        judge = Guitar::Hand.grading
        hand = T.let(nil, T.nilable(Integer))
        before = T.let(0.0, Float)
        steps.map do |step|
          next 0.0 unless step.shape.hand

          now = clock.seconds_at(step.tick)
          from = hand
          shape = T.must(judge.finger(step.shape.places, max_span: ANY_SPAN))
          hand = T.must(judge.move(from, shape:).first)
          cost = from ? judge.chord_jump(from:, to: hand, shape:, seconds: now - before) : 0.0
          before = now
          cost
        end
      end

      # What each moment costs, coming from the one before.
      T::Sig::WithoutRuntime.sig {
        params(steps: T::Array[Guitar::Step], clock: Songs::Clock).returns(T::Array[Float])
      }
      def self.costs_of(steps, clock:)
        judge = Guitar::Hand.grading
        from = T.let(nil, T.nilable(Guitar::Hand::Shape))
        hand = T.let(nil, T.nilable(Integer))
        before = T.let(nil, T.nilable(Float))
        steps.map do |step|
          now = clock.seconds_at(step.tick)
          gap = before ? now - before : Guitar::Solver::LONG_AGO
          to = T.must(judge.finger(step.shape.places, max_span: ANY_SPAN))
          move, hand = judge.transition(from:, hand:, to:, gap:)
          from = to
          before = now
          to.cost + move
        end
      end
    end
  end
end
