# typed: strict
# frozen_string_literal: true

module Mertz
  module Teaching
    module Insights
      # Finds the parts of a piece that come back, so that nobody learns them twice.
      class Form
        extend T::Sig

        # The fewest measures in a row that are worth calling a part.
        SHORTEST = 4

        # Measures that are the same, first and then again.
        class Return < T::Struct
          const :first, T::Range[Integer]
          const :again, T::Range[Integer]
        end

        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).void }
        def initialize(tab)
          @tab = tab
          @measures = T.let(tab.measures, T::Array[Songs::Measure])
          steps = tab.steps.group_by { |step| tab.measure_at(step.tick) }
          @figures = T.let(
            @measures.map { |measure|
              steps.fetch(measure, []).map { |step| [step.tick - measure.start, step.shape.pitches.max] }
            },
            T::Array[T::Array[[Integer, T.nilable(Integer)]]]
          )
        end

        # The longest ones first, and none inside another.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Return]) }
        def returns
          found = T.let([], T::Array[[Integer, Integer, Integer]])
          @figures.each_index do |late|
            (0...late).each do |early|
              next if early.positive? && same?(early - 1, late - 1)

              length = length_from(early, late)
              found << [length, early, late] if length >= SHORTEST
            end
          end

          apart(found.sort_by { |length, early, late| [-length, late, early] })
        end

        # The share of the measures that are new.
        T::Sig::WithoutRuntime.sig { returns(Float) }
        def new_share
          again = returns.flat_map { |one| one.again.to_a }.uniq
          1 - again.size.fdiv(@measures.size)
        end

        private

        T::Sig::WithoutRuntime.sig { params(one: Integer, other: Integer).returns(T::Boolean) }
        def same?(one, other) = @figures.fetch(one).any? && @figures[one] == @figures[other]

        T::Sig::WithoutRuntime.sig { params(early: Integer, late: Integer).returns(Integer) }
        def length_from(early, late)
          most = [late - early, @figures.size - late].min
          (0...most).find { |step| !same?(early + step, late + step) } || most
        end

        T::Sig::WithoutRuntime.sig { params(found: T::Array[[Integer, Integer, Integer]]).returns(T::Array[Return]) }
        def apart(found)
          taken = T.let(Set.new, T::Set[Integer])
          kept = found.select { |length, _, late|
            (late...late + length).none? { |index| taken.include?(index) } && taken.merge(late...late + length)
          }
          kept.map { |length, early, late| Return.new(first: numbers(early, length:), again: numbers(late, length:)) }
        end

        T::Sig::WithoutRuntime.sig { params(from: Integer, length: Integer).returns(T::Range[Integer]) }
        def numbers(from, length:) = T.must(@measures[from]).number..T.must(@measures[from + length - 1]).number
      end
    end
  end
end
