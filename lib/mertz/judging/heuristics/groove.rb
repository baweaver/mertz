# typed: strict
# frozen_string_literal: true

module Mertz
  module Judging
    module Heuristics
      # How much all the measures have the same rhythm.
      #
      # Source
      # - S.-L. Wu and Y.-H. Yang, "The Jazz Transformer on the Front Line", 2020, who call it grooving pattern
      #   similarity. https://arxiv.org/abs/2008.01307
      #
      # Method
      # A measure has 64 places, and each has a note or not. Two measures are as similar as the share of the places
      # where they agree. The answer is the average over all pairs of measures.
      #
      # Why it was chosen
      # Written jazz had 0.86, and what a computer made up 0.76 at best. It asks about the whole piece, where
      # the question about the measure before only looks one back.
      #
      # What is different
      # Their code takes 1000 pairs at random from a long piece, and this takes them all. Since most of the 64 places are empty in any music, all the numbers are high, and it tells less
      # here than the questions that only count notes.
      class Groove
        extend T::Sig

        # Places in a measure.
        PLACES = 64

        T::Sig::WithoutRuntime.sig { params(bars: Bars).void }
        def initialize(bars)
          @patterns = T.let(
            bars.all.map { |bar| bar.notes.map { |place, _, _| place * PLACES / bar.length }.uniq },
            T::Array[T::Array[Integer]]
          )
        end

        T::Sig::WithoutRuntime.sig { returns(T::Hash[Symbol, Float]) }
        def answers
          pairs = @patterns.combination(2).map { |pair|
            one, other = pair
            different = T.must(one).size + T.must(other).size - 2 * (T.must(one) & T.must(other)).size
            1 - different.fdiv(PLACES)
          }
          {grooving_similarity: pairs.sum(0.0) / [pairs.size, 1].max}
        end
      end
    end
  end
end
