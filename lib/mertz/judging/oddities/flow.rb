# typed: strict
# frozen_string_literal: true

module Mertz
  module Judging
    class Oddities
      # Whole passages that lurch: long and short gaps by turns, in no pattern, or a tune that
      # zigzags. A passage can't be its own yardstick for this, so other pieces are.
      class Flow < Search
        # Moments that are looked at together, and how far on the next look is.
        PASSAGE = 16
        STEP = 4

        # Two gaps are uneven by the doublings between them. A pattern that comes back, such as
        # a dotted rhythm, is even, so a gap may also be compared with those up to so many
        # moments before it.
        PATTERN = 6

        # What 99 of 100 passages stay under, out of 35,000 in 325 pieces.
        UNEVEN = 0.92
        ZIGZAG = 0.73

        # Semitones that a zigzag moves at least, each way.
        WIDE = 5

        # How sure that makes it, and what a recording that is just as uneven takes away.
        JAGGED = 0.5
        PER_SHARE = 0.4

        T::Sig::WithoutRuntime.sig { override.returns(T::Array[Oddity]) }
        def call
          rough = (0..moments.size - PASSAGE).step(STEP).filter_map { |from|
            share = roughness(from)
            [from, share] if share > 1
          }
          groups = rough.slice_when { |(one, _), (other, _)| other > one + PASSAGE }
          groups.map do |group|
            first, last = group.map(&:first).minmax
            worst = group.map(&:last).max
            oddity(:jagged, first, to: last + PASSAGE - 1, sure: JAGGED + PER_SHARE * (worst - 1))
          end
        end

        # How rough a passage is, where 1 is as rough as other pieces get.
        T::Sig::WithoutRuntime.sig { params(from: Integer).returns(Float) }
        def roughness(from) = [unevenness(from) / UNEVEN, zigzag(from) / ZIGZAG].max

        # The average distance of a gap from the nearest of those a pattern could repeat, in
        # doublings. The best pattern for the passage counts.
        T::Sig::WithoutRuntime.sig { params(from: Integer).returns(Float) }
        def unevenness(from)
          gaps = T.must(seconds[from, PASSAGE - 1]).map { |gap| Math.log2(gap) }
          (1..PATTERN)
            .map { |by|
              pairs = gaps.drop(by).zip(gaps)
              pairs.sum(0.0) { |one, other| (one - T.must(other)).abs } / pairs.size
            }
            .min ||
            0.0
        end

        # The share of the tune's notes that turn back after a wide step, unless that comes back
        # as a figure too.
        T::Sig::WithoutRuntime.sig { params(from: Integer).returns(Float) }
        def zigzag(from)
          tune = T.must(moments[from, PASSAGE]).filter_map { |one| one.notes.find(&:tune)&.pitch }
          return 0.0 if tune.size < PASSAGE / 2

          moves = tune.each_cons(2).map { |one, other| T.must(other) - T.must(one) }
          turns = moves.each_cons(2).reject { |one, other| moves.each_cons(2).count([one, other]) > 2 }
          turns
            .count { |one, other|
              [T.must(one).abs, T.must(other).abs].min >= WIDE && T.must(one).positive? != T.must(other).positive?
            }
            .fdiv(moves.size)
        end
      end
    end
  end
end
