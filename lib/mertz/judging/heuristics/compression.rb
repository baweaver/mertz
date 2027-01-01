# typed: strict
# frozen_string_literal: true

module Mertz
  module Judging
    module Heuristics
      # How small a tune can be packed.
      #
      # Sources
      # - C. Louboutin and D. Meredith, "Using general-purpose compression algorithms for music analysis",
      #   2016. https://doi.org/10.1080/09298215.2015.1133656
      # - J. Ziv and A. Lempel, "A Universal Algorithm for Sequential Data Compression", 1977, known as LZ77.
      #   https://doi.org/10.1109/TIT.1977.1055714
      #
      # Method
      # The tune is a list of intervals, each with the time to the next note. LZ77 goes through it and names each
      # stretch by where it came before, and then the one thing that is new. The answer is how many notes there are
      # for each name, in doublings.
      #
      # Why it was chosen
      # The best account of a piece is the shortest. In fugues by Bach, Louboutin and Meredith found that the smaller a
      # way of packing makes the music, the better it finds the subjects. LZ77 also did well at telling families of
      # folk songs apart, among other ways. Unlike the other questions it needs no measures, so a barline in the wrong
      # place can't fool it.
      #
      # What is different
      # They compared four ways of packing and several ways to write down a tune. This is one of each.
      class Compression
        extend T::Sig

        # An interval in semitones, and the ticks to the next note.
        Move = T.type_alias { [Integer, Integer] }

        T::Sig::WithoutRuntime.sig { params(bars: Bars).void }
        def initialize(bars)
          @moves = T.let(
            bars.tune.each_cons(2).map { |one, other|
              [T.must(other).last - T.must(one).last, T.must(other).first - T.must(one).first]
            },
            T::Array[Move]
          )
        end

        # Notes for each stretch that has to be named, as doublings.
        T::Sig::WithoutRuntime.sig { returns(T::Hash[Symbol, Float]) }
        def answers = {compression: Math.log2([@moves.size, 1].max.fdiv([stretches, 1].max))}

        private

        T::Sig::WithoutRuntime.sig { returns(Integer) }
        def stretches
          at = count = 0
          while at < @moves.size
            at += longest(at) + 1
            count += 1
          end

          count
        end

        # How far what comes next has been before.
        T::Sig::WithoutRuntime.sig { params(at: Integer).returns(Integer) }
        def longest(at)
          starts = places.fetch(@moves.fetch(at)).take_while { |place| place < at }
          starts
            .map { |start|
              length = 0
              length += 1 while at + length < @moves.size && @moves[start + length] == @moves[at + length]
              length
            }
            .max ||
            0
        end

        T::Sig::WithoutRuntime.sig { returns(T::Hash[Move, T::Array[Integer]]) }
        def places
          @places ||= T.let(
            @moves.each_index.group_by { |index| @moves.fetch(index) },
            T.nilable(T::Hash[Move, T::Array[Integer]])
          )
        end
      end
    end
  end
end
