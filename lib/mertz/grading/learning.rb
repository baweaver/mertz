# typed: strict
# frozen_string_literal: true

module Mertz
  module Grading
    # How much a player's hands have to learn for a tab, in notes. A grip counts once however
    # many notes it plucks, a scale counts for less than its notes, and a measure only for what
    # is different from the closest one before it, at any fret and on any strings.
    class Learning
      extend T::Sig

      # What a note costs that the grip has already, and one in a scale.
      AGAIN = 0.2
      SCALE = 0.4

      # What a measure costs that is nearly like an earlier one, or the same shapes somewhere
      # else, as a share of what it costs by itself. The notes that differ come on top.
      NEARLY = 0.2

      # How many strings across to look for the same shapes.
      ACROSS = T.let(-2..2, T::Range[Integer])

      # Where a note is: its tick in the measure, and its string.
      Spot = T.type_alias { [Integer, Integer] }

      # Spot => fret.
      Figure = T.type_alias { T::Hash[Spot, Integer] }

      # Spot => what the note there costs.
      Costs = T.type_alias { T::Hash[Spot, Float] }

      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).void }
      def initialize(tab)
        @tab = tab
        @costs = T.let(costs, Costs)
      end

      T::Sig::WithoutRuntime.sig { returns(Float) }
      def notes
        # Each with how it looks some strings across. One that came before is only kept once.
        seen = T.let({}, T::Hash[Figure, T::Array[Figure]])
        # Not in the block of a sum, which may run twice for the first of them.
        new = figures.map do |figure, costs|
          whole = costs.values.sum
          nearest = seen.key?(figure) ? 0.0 : seen.each_value.map { |moved| beyond(figure, moved, costs:) }.min
          seen[figure] ||= across(figure)
          [nearest, whole].compact.min.to_f
        end

        new.sum(0.0)
      end

      private

      # Each measure as what is fretted where, and what that costs by itself.
      T::Sig::WithoutRuntime.sig { returns(T::Array[[Figure, Costs]]) }
      def figures
        @tab.steps.group_by { |step| @tab.measure_at(step.tick) }.map do |measure, steps|
          struck = steps.flat_map { |step|
            step.shape.places.map { |_, string, fret| [step.tick, string, fret] }
          }
          figure = struck.to_h { |tick, string, fret| [[tick - measure.start, string], fret] }
          costs = struck.to_h { |tick, string, _|
            [[tick - measure.start, string], @costs.fetch([tick, string])]
          }
          [figure, costs]
        end
      end

      # What every note costs, going by the grips and the scales.
      T::Sig::WithoutRuntime.sig { returns(Costs) }
      def costs
        found = T.let({}, Costs)
        Guitar::Patterns.grips(@tab.steps).each do |run|
          known = T.let(Set.new, T::Set[Guitar::Patterns::Place])
          run.each do |step|
            step.shape.places.each { |place| found[[step.tick, place[1]]] = known.add?(place) ? 1.0 : AGAIN }
          end
        end

        Guitar::Patterns.scales(@tab.steps).each do |step|
          spot = [step.tick, T.must(step.shape.places.first)[1]]
          found[spot] = [found.fetch(spot), SCALE].min
        end

        found
      end

      # The same figure as many strings across as it may go.
      T::Sig::WithoutRuntime.sig { params(figure: Figure).returns(T::Array[Figure]) }
      def across(figure)
        ACROSS.map { |strings| figure.transform_keys { |tick, string| [tick, string + strings] } }
      end

      # What a figure costs for somebody who knows another one, which is given some strings across.
      T::Sig::WithoutRuntime.sig { params(figure: Figure, moved: T::Array[Figure], costs: Costs).returns(Float) }
      def beyond(figure, moved, costs:)
        nearly = NEARLY * costs.values.sum
        moved
          .map { |other|
            nearly + frets_apart(figure, other).map { |frets| new_in(figure, other, frets:, costs:) }.min.to_f
          }
          .min
          .to_f
      end

      # How far up the neck to move the other one: not at all, or as most of its notes would.
      T::Sig::WithoutRuntime.sig { params(figure: Figure, other: Figure).returns(T::Array[Integer]) }
      def frets_apart(figure, other)
        moves = figure.filter_map { |spot, fret|
          from = other[spot]
          fret - from if from && from.positive? && fret.positive?
        }
        [0, moves.tally.max_by(&:last)&.first].compact.uniq
      end

      # What the notes cost that the other doesn't have. Open strings can't move.
      T::Sig::WithoutRuntime.sig { params(figure: Figure, other: Figure, frets: Integer, costs: Costs).returns(Float) }
      def new_in(figure, other, frets:, costs:)
        figure.sum(0.0) do |spot, fret|
          from = other[spot]
          open = fret.zero? || from&.zero?
          known = from && fret - from == (open ? 0 : frets)
          known ? 0.0 : costs.fetch(spot)
        end
      end
    end
  end
end
