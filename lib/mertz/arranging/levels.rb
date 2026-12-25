# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    # The same tab for players of different levels: easy, main and full. Main is the fullest
    # below Grade 6, and there are fewer than three if some would come out alike.
    class Levels
      extend T::Sig

      # An estimate below this rounds to Grade 5 or less, and one up to EASY to about 3.
      BELOW_SIX = 5.5
      EASY = 3.7

      # The ceilings to try, from the hardest.
      CEILINGS = T.let([4, 3, 2, 1].freeze, T::Array[Integer])

      # The least of the tune that a version may keep.
      TUNE_KEPT = 0.9
      EASY_TUNE_KEPT = 0.85

      # In grades. Two versions that are closer aren't worth having both.
      APART = 0.4

      # highlights are measures that may be harder. Without any the high point is found.
      sig { params(full: Tab, highlights: T.nilable(T::Array[T::Range[Integer]])).void }
      def initialize(full, highlights: nil)
        @full = full
        @highlights = T.let(
          highlights || [Climax.new(full).measures].compact,
          T::Array[T::Range[Integer]]
        )
      end

      # Name => tab, with main first.
      sig { returns(T::Hash[Symbol, Tab]) }
      def call
        easy = easier.find { |tab| grade(tab) <= EASY && kept(tab) >= EASY_TUNE_KEPT }
        {
          main:,
          easy: (easy if easy && grade(easy) < grade(main) - APART),
          full: (@full if grade(@full) > grade(main) + APART)
        }.compact
      end

      # The fullest that is easy enough, or as near as it gets.
      sig { returns(Tab) }
      def main = @main ||= T.let(main?(@full) ? @full : main_of([@full, *easier]), T.nilable(Tab))

      private

      # From the hardest. Staying below Grade 6 matters more than a fuller high point.
      sig { returns(T::Array[Tab]) }
      def easier
        @easier ||= T.let(
          simpler(@highlights).then { |tabs|
            tabs.none? { |tab| main?(tab) } && @highlights.any? ? simpler([]) : tabs
          },
          T.nilable(T::Array[Tab])
        )
      end

      sig { params(highlights: T::Array[T::Range[Integer]]).returns(T::Array[Tab]) }
      def simpler(highlights)
        CEILINGS.map { |ceiling| Simplifier.new(@full, ceiling:, highlights:).call }
      end

      # The fullest that is easy enough, or else the easiest that keeps the tune.
      sig { params(tabs: T::Array[Tab]).returns(Tab) }
      def main_of(tabs)
        whole = tabs.select { |tab| kept(tab) >= TUNE_KEPT }
        whole.find { |tab| main?(tab) } || T.must(whole.min_by { |tab| grade(tab) })
      end

      sig { params(tab: Tab).returns(T::Boolean) }
      def main?(tab) = grade(tab) < BELOW_SIX && kept(tab) >= TUNE_KEPT

      sig { params(tab: Tab).returns(Float) }
      def grade(tab) = Abrsm.estimate(tab)

      # The share of the tune that is left, going by the top notes if nothing is marked.
      sig { params(tab: Tab).returns(Float) }
      def kept(tab)
        whole = @full.markings.lead.size
        whole.zero? ? tab.steps.size.fdiv(@full.steps.size) : tab.markings.lead.size.fdiv(whole)
      end
    end
  end
end
