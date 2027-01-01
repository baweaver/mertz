# typed: strict
# frozen_string_literal: true

module Mertz
  module Judging
    module Heuristics
      # Whether a few things come often and many seldom, the way words do in a language.
      #
      # Source
      # - B. Manaris and others, "Zipf's Law, Music Classification, and Aesthetics", 2005.
      #   https://muse.jhu.edu/article/180170
      #
      # Method
      # Intervals are counted, and so are pitches together with the time to the next note. With the most common first,
      # the logarithms of rank and number fall near a line, and by the law of Zipf it goes down by one. The answer is
      # how far the lines are from that.
      #
      # Why it was chosen
      # Manaris and others found that music which people call pleasant follows it. It asks about proportion, which
      # nothing else here does. It doesn't tell written music from mistakes, 41 times in 100 where a coin gets 50, and others have
      # doubted it as well. So it is weighed at next to nothing, and stays to show what was tried.
      #
      # What is different
      # They use many more counts, and a trained network on top.
      class Proportions
        extend T::Sig

        # Of the line.
        SLOPE = -1.0

        # Fewer kinds have no line.
        FEWEST = 3

        T::Sig::WithoutRuntime.sig { params(bars: Bars).void }
        def initialize(bars)
          moves = bars.tune.each_cons(2).map { |one, other|
            [T.must(other).last - T.must(one).last, T.must(other).first - T.must(one).first]
          }
          pitches = bars.tune.drop(1).map(&:last)
          @kinds = T.let(
            [moves.map(&:first), pitches.zip(moves.map(&:last))],
            T::Array[T::Array[T.untyped]]
          )
        end

        # How near the lines are to that one.
        T::Sig::WithoutRuntime.sig { returns(T::Hash[Symbol, Float]) }
        def answers = {zipf: -@kinds.sum(0.0) { |list| (slope(list.tally.values) - SLOPE).abs } / @kinds.size}

        private

        T::Sig::WithoutRuntime.sig { params(counts: T::Array[Integer]).returns(Float) }
        def slope(counts)
          return 0.0 if counts.size < FEWEST

          points = counts.sort.reverse.map.with_index(1) { |count, rank| [Math.log(rank), Math.log(count)] }
          across, up = points.transpose.map { |list| list.sum(0.0) / list.size }
          points.sum(0.0) { |x, y| (x.to_f - across.to_f) * (y.to_f - up.to_f) } /
            points.sum(0.0) { |x, _| (x.to_f - across.to_f) ** 2 }
        end
      end
    end
  end
end
