# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    # The same tab for players of different levels: easy, main and full. Main is the fullest
    # that isn't too difficult, and there are fewer than three if some would come out alike.
    class Levels
      extend T::Sig

      # The most that each may be before rounding, on the scale of Grade#strain.
      MAIN = 4.5
      EASY = 2.5

      # The ceilings to try, from the hardest.
      CEILINGS = T.let([4, 3, 2, 1].freeze, T::Array[Integer])

      # The least of the tune that a version may keep.
      TUNE_KEPT = 0.9
      EASY_TUNE_KEPT = 0.85

      # Two versions that are closer in difficulty aren't worth having both.
      APART = 0.5

      # highlights are measures that may be harder. Without any the high point is found. most is
      # how hard the main version may be, and keep_height leaves the tune in its octave.
      sig {
        params(full: Tab, highlights: T.nilable(T::Array[T::Range[Integer]]), most: Float, keep_height: T::Boolean).void
      }
      def initialize(full, highlights: nil, most: MAIN, keep_height: false)
        @full = full
        @keep_height = keep_height
        @most = most
        @highlights = T.let(
          highlights || [Climax.new(full).measures].compact,
          T::Array[T::Range[Integer]]
        )
      end

      # Name => tab, with main first.
      sig { returns(T::Hash[Symbol, Tab]) }
      def call
        easy = easier.find { |tab| strain(tab) <= EASY && kept(tab) >= EASY_TUNE_KEPT }
        {
          main:,
          easy: (easy if easy && strain(easy) < strain(main) - APART),
          full: (@full if high? || strain(@full) > strain(main) + APART)
        }.compact
      end

      # The fullest that is easy enough, or as near as it gets.
      sig { returns(Tab) }
      def main
        @main ||= T.let(
          main?(@full) && !high? ? @full : main_of([*(@full unless high?), *easier]),
          T.nilable(Tab)
        )
      end

      private

      # Whether the full version spends too long high up the neck.
      sig { returns(T::Boolean) }
      def high? = Simplifier.new(@full, ceiling: T.must(CEILINGS.first), keep_height: @keep_height).high?

      # From the hardest. Being playable matters more than a fuller high point.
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
        ceilings = @most > MAIN ? [@most.floor, *CEILINGS].uniq : CEILINGS
        ceilings.map { |ceiling| Simplifier.new(@full, ceiling:, highlights:, keep_height: @keep_height).call }
      end

      # The fullest that is easy enough, or else the easiest that keeps the tune, or the one that
      # keeps the most of it.
      sig { params(tabs: T::Array[Tab]).returns(Tab) }
      def main_of(tabs)
        whole = tabs.select { |tab| kept(tab) >= TUNE_KEPT }
        whole.find { |tab| main?(tab) } ||
          whole.min_by { |tab| strain(tab) } ||
          T.must(tabs.max_by { |tab| kept(tab) })
      end

      sig { params(tab: Tab).returns(T::Boolean) }
      def main?(tab) = strain(tab) <= @most && kept(tab) >= TUNE_KEPT

      sig { params(tab: Tab).returns(Float) }
      def strain(tab) = tab.grade.strain

      # The share of the tune that is left, going by the top notes if nothing is marked.
      sig { params(tab: Tab).returns(Float) }
      def kept(tab)
        whole = @full.markings.lead.size
        whole.zero? ? tab.steps.size.fdiv(@full.steps.size) : tab.markings.lead.size.fdiv(whole)
      end
    end
  end
end
