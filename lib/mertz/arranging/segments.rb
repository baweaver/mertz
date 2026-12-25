# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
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

      sig { params(tab: Tab).void }
      def initialize(tab)
        @tab = tab
        @steps = T.let(
          tab.steps.group_by { |step| tab.measure_at(step.tick) },
          T::Hash[Measure, T::Array[Step]]
        )
      end

      # Measures => tab, the longest first.
      sig { returns(T::Hash[T::Range[Integer], Tab]) }
      def call
        found = runs.filter_map { |measures|
          numbers = T.must(measures.first).number..T.must(measures.last).number
          part = @tab.excerpt(numbers)
          [numbers, part] if Abrsm.estimate(part) < BELOW_SIX
        }
        found.max_by(MOST) { |numbers, _| numbers.count }.to_h
      end

      private

      # Phrases in a row with nothing too hard in them.
      sig { returns(T::Array[T::Array[Measure]]) }
      def runs
        phrases = Phrases.of(@tab)
        groups = phrases.chunk_while { |one, following| easy?(one) && easy?(following) }
        groups.map(&:flatten).select { |measures| measures.size >= SHORTEST && easy?(measures) }
      end

      sig { params(measures: T::Array[Measure]).returns(T::Boolean) }
      def easy?(measures)
        size = [Spikes::WINDOW, measures.size].min
        measures.each_cons(size).all? do |few|
          inside = few.flat_map { |measure| @steps.fetch(measure, []) }
          inside.empty? || Grade.for(inside, clock: @tab.clock).strain <= HARDEST
        end
      end
    end

    # Where a tune breathes.
    module Phrases
      extend T::Sig

      # Measures, cut wherever the tune rests or holds a long note before the barline. among is
      # which of them to look at, usually all.
      sig do
        params(tab: Tab, long: Integer, among: T::Array[Measure]).returns(T::Array[T::Array[Measure]])
      end
      def self.of(tab, long: HALF, among: tab.measures)
        lead = tab.markings.lead
        sung = tab.steps.filter_map { |step|
          pitch = lead.empty? ? step.ends.keys.max : lead[step.tick]
          [step.tick, step.ends.fetch(pitch, step.tick)] if pitch
        }
        among.slice_when { |_, following| breath?(sung, at: following.start, long:) }.to_a
      end

      # sung is where each note of the tune starts and stops.
      sig { params(sung: T::Array[[Integer, Integer]], at: Integer, long: Integer).returns(T::Boolean) }
      def self.breath?(sung, at:, long:)
        index = sung.bsearch_index { |start, _| start >= at } || sung.size
        return true if index.zero?

        start, stop = T.must(sung[index - 1])
        stop < at || at - start >= long
      end
    end
  end
end
