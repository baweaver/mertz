# typed: strict
# frozen_string_literal: true

module Mertz
  module Judging
    class Oddities
      # A tune that hops about where it should be smooth, or gets lost.
      class Tune < Search
        # A hop goes further than a fifth and straight back.
        LEAP = 7

        # In smooth passages of other pieces the tune hops less than this in nineteen of twenty
        # cases, and in half of them never.
        HOPS = 0.143
        PASSAGE = 8
        SMOOTH_HOP = 0.3
        MORE = 0.25
        SUREST = 0.95

        # A smooth passage has notes this long, in seconds, most of which lead into the next.
        SLOW = 0.34
        JOINED = 0.6
        GAP = 2

        # An octave away the note would lie between its neighbors, which are this close.
        CLOSE = 5
        BETWEEN = 4
        WRONG_OCTAVE = 0.65
        SELDOM = 0.1

        # Beats of accompaniment without a tune, and moments in them.
        WITHOUT = 10
        MOMENTS = 8
        LOST = 0.6

        FEWEST = 12

        T::Sig::WithoutRuntime.sig { override.returns(T::Array[Oddity]) }
        def call = sung.size < FEWEST ? [] : hops + lost

        private

        # Each note of the tune with the place of its moment.
        T::Sig::WithoutRuntime.sig { returns(T::Array[[Note, Integer]]) }
        def sung
          @sung ||= T.let(
            moments.each_with_index.filter_map { |one, index|
              note = one.notes.find(&:tune)
              [note, index] if note
            },
            T.nilable(T::Array[[Note, Integer]])
          )
        end

        T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
        def pitches = @pitches ||= T.let(sung.map { |note, _| note.pitch }, T.nilable(T::Array[Integer]))

        T::Sig::WithoutRuntime.sig { returns(T::Array[Oddity]) }
        def hops
          hop = pitches.each_index.map { |at| hop?(at) }
          turns = (1...pitches.size - 1).map { |at| turn(at) }.tally
          hop.each_index.select { |at| hop[at] }.filter_map do |at|
            sure = hop_sure(at, hop:, once: turns[turn(at)] == 1)
            oddity(:hop, T.must(sung[at]).last, sure:, pitch: pitches[at]) if sure.positive?
          end
        end

        # Hops all through a smooth passage are odd, and so is a single one that an octave mends.
        T::Sig::WithoutRuntime.sig { params(at: Integer, hop: T::Array[T::Boolean], once: T::Boolean).returns(Float) }
        def hop_sure(at, hop:, once:)
          near = T.must(hop[[at - PASSAGE, 0].max..at + PASSAGE])
          many = near.count(true).fdiv(near.size)
          return [SMOOTH_HOP + MORE * many / HOPS, SUREST].min if many > HOPS && smooth?(at)

          once && many < SELDOM && wrong_octave?(at) ? WRONG_OCTAVE : 0.0
        end

        # The way to a note and on from it.
        T::Sig::WithoutRuntime.sig { params(at: Integer).returns([Integer, Integer]) }
        def turn(at)
          before, here, after = T.must(pitches[at - 1..at + 1])
          [T.must(here) - T.must(before), T.must(after) - T.must(here)]
        end

        T::Sig::WithoutRuntime.sig { params(at: Integer).returns(T::Boolean) }
        def hop?(at)
          return false if at.zero? || at == pitches.size - 1

          away, back = turn(at)
          [away.abs, back.abs].min > LEAP && away.positive? != back.positive?
        end

        T::Sig::WithoutRuntime.sig { params(at: Integer).returns(T::Boolean) }
        def wrong_octave?(at)
          before, here, after = T.must(pitches[at - 1..at + 1]).map(&:to_i)
          return false if (T.must(before) - T.must(after)).abs > CLOSE

          [OCTAVE, -OCTAVE].any? { |by|
            [before, after].all? { |near| (T.must(here) + by - T.must(near)).abs <= BETWEEN }
          }
        end

        T::Sig::WithoutRuntime.sig { params(at: Integer).returns(T::Boolean) }
        def smooth?(at)
          near = T.must(sung[[at - PASSAGE, 0].max..at + PASSAGE])
          pairs = near.each_cons(2).to_a
          waits = pairs.map { |one, other| moment(T.must(other).last).seconds - moment(T.must(one).last).seconds }
          joined = pairs.count { |one, other| T.must(one).first.stop >= moment(T.must(other).last).tick - GAP }
          middle(waits) >= SLOW && joined > JOINED * pairs.size
        end

        # The accompaniment goes on by itself in the middle of the music.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Oddity]) }
        def lost
          sung.map(&:last).each_cons(2).filter_map do |one, other|
            one, other = T.must(one), T.must(other)
            long = moment(other).tick - moment(one).tick
            oddity(:lost_tune, one, sure: LOST, to: other - 1) if long > WITHOUT * BEAT && other - one > MOMENTS
          end
        end
      end
    end
  end
end
