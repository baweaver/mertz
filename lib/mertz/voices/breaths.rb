# typed: strict
# frozen_string_literal: true

module Mertz
  module Voices
    # Where the phrases of a tune start. It looks at the whole tune at once, as Temperley's Grouper
    # does: a phrase starts after a gap, has about eight notes, and starts in the same place of
    # its measure as the one before.
    #
    # The three rules are PSPR 1 to 3 as Pearce, Müllensiefen and Wiggins give them.
    # https://zenodo.org/records/1417115
    class Breaths
      extend T::Sig

      # What each rule is worth next to a gap. Fitted to where the words of songs have a comma or a full stop.
      LENGTH = 2.0
      PARALLEL = 1.0

      # For any rest before it, however short.
      REST = 6.0

      # Notes in a phrase, in doublings, and the most there can be.
      USUAL = 3
      MOST = 40

      # Costs and gains, and the phrase starts that lead there.
      Way = T.type_alias { [Float, T::Array[Integer]] }

      T::Sig::WithoutRuntime.sig {
        params(tune: T::Array[Span], measures: T::Array[Songs::Measure], length: Float, parallel: Float, rest: Float)
          .void
      }
      def initialize(tune, measures:, length: LENGTH, parallel: PARALLEL, rest: REST)
        @tune = T.let(tune.uniq(&:first), T::Array[Span])
        @measures = measures
        @length = length
        @parallel = parallel
        @rest = rest
      end

      # The ticks of the notes that phrases start with.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
      def starts = places.map { |index| T.must(@tune[index]).first }

      # The same as places in the tune.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
      def places
        return [] if @tune.empty?

        # The best way to have a phrase end before each note.
        ways = T.let([[0.0, []]], T::Array[Way])
        (1..@tune.size).each { |finish| ways << best(ways, finish:) }
        T.must(ways.last).last
      end

      private

      T::Sig::WithoutRuntime.sig { params(ways: T::Array[Way], finish: Integer).returns(Way) }
      def best(ways, finish:)
        T.must(
          ([finish - MOST, 0].max...finish)
            .map { |start|
              worth, before = T.must(ways[start])
              [worth + worth_of(start, finish:, before: before.last), [*before, start]]
            }
            .max_by(&:first)
        )
      end

      # Of the phrase from one note to another. Longer ones count for more, so that many short ones
      # aren't better than a few.
      T::Sig::WithoutRuntime.sig { params(start: Integer, finish: Integer, before: T.nilable(Integer)).returns(Float) }
      def worth_of(start, finish:, before:)
        off = (Math.log2(finish - start) - USUAL).abs
        alike = before && place_of(start) == place_of(before) ? @parallel : 0.0
        opening = start.zero? ? 0.0 : T.must(gaps[start]) - 1 + (rest_before?(start) ? @rest : 0.0)
        opening + alike - @length * off
      end

      # From each note back to the one before: from start to start and from stop to start, next to
      # the usual time between two starts.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Float]) }
      def gaps
        @gaps ||= T.let(
          begin
            pairs = @tune.each_cons(2).map { |one, other|
              T.must(other).first - T.must(one).first + [T.must(other).first - T.must(one)[1], 0].max
            }
            usual = [T.must(@tune.last).first - T.must(@tune.first).first, 1].max.fdiv([pairs.size, 1].max)
            [0.0, *pairs.map { |pair| pair / usual }]
          end,
          T.nilable(T::Array[Float])
        )
      end

      T::Sig::WithoutRuntime.sig { params(index: Integer).returns(T::Boolean) }
      def rest_before?(index) = T.must(@tune[index]).first > T.must(@tune[index - 1])[1]

      # Ticks into its measure.
      T::Sig::WithoutRuntime.sig { params(index: Integer).returns(Integer) }
      def place_of(index)
        @place_of ||= T.let(
          @tune.map { |start, _, _|
            at = (@measures.bsearch_index { |measure| measure.start > start } || @measures.size) - 1
            start - T.must(@measures[[at, 0].max]).start
          },
          T.nilable(T::Array[Integer])
        )
        @place_of.fetch(index)
      end
    end
  end
end
