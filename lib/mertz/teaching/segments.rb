# typed: strict
# frozen_string_literal: true

module Mertz
  module Teaching
    # The parts of a tab that can be played as they are, for a piece that is too hard as a
    # whole. Each is as long as it can be and stays below ABRSM Grade 6.
    class Segments
      extend T::Sig

      # An estimate below this rounds to Grade 5 or less.
      BELOW_SIX = 5.5

      # Measures. A shorter one is a phrase and not a piece.
      SHORTEST = 8
      MOST = 3

      # The difficulty that three measures in a row may have.
      HARDEST = 6.0

      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).void }
      def initialize(tab)
        @tab = tab
        @steps = T.let(
          tab.steps.group_by { |step| tab.measure_at(step.tick) },
          T::Hash[Songs::Measure, T::Array[Guitar::Step]]
        )
      end

      # Measures => tab, the longest first.
      T::Sig::WithoutRuntime.sig { returns(T::Hash[T::Range[Integer], Tabs::Tab]) }
      def call
        found = runs.filter_map { |measures|
          numbers = T.must(measures.first).number..T.must(measures.last).number
          part = @tab.excerpt(numbers)
          [numbers, part] if Grading::Abrsm.estimate(part) < BELOW_SIX
        }
        found.max_by(MOST) { |numbers, _| numbers.count }.to_h
      end

      private

      # Phrases in a row with nothing too hard in them.
      T::Sig::WithoutRuntime.sig { returns(T::Array[T::Array[Songs::Measure]]) }
      def runs
        phrases = Voices::Phrases.of(@tab)
        groups = phrases.chunk_while { |one, following| easy?(one) && easy?(following) }
        groups.map(&:flatten).select { |measures| measures.size >= SHORTEST && easy?(measures) }
      end

      T::Sig::WithoutRuntime.sig { params(measures: T::Array[Songs::Measure]).returns(T::Boolean) }
      def easy?(measures)
        size = [Grading::Spikes::WINDOW, measures.size].min
        measures.each_cons(size).all? do |few|
          inside = few.flat_map { |measure| @steps.fetch(measure, []) }
          inside.empty? || @tab.grade_of(inside).strain <= HARDEST
        end
      end
    end
  end
end
