# typed: strict
# frozen_string_literal: true

module Mertz
  module Judging
    module Heuristics
      # How much a piece is like itself, by comparing every measure with every other.
      #
      # Sources
      # - K. Shibata, E. Nakamura and K. Yoshii, "Non-local musical statistics as guides for audio-to-score
      #   piano transcription", 2021. https://arxiv.org/abs/2008.12710
      # - S.-L. Wu and Y.-H. Yang, "The Jazz Transformer on the Front Line", 2020.
      #   https://arxiv.org/abs/2008.01307
      # - M. Müller, N. Jiang and P. Grosche, "A Robust Fitness Measure for Capturing Repetitions in Music
      #   Recordings", 2013. https://doi.org/10.1109/TASL.2012.2227732
      #
      # Method
      # Two measures are alike by the notes that they share, as a place and a pitch, and by the lengths that they
      # share, as a place and a length. Each is twice what is in both, over what is in each, and the two are
      # averaged (equations 8 to 10 of Shibata and others).
      #
      # Auto-similarity is how alike two measures are that lie so many apart, on average (equation 11). The answer
      # is the distance where that is highest.
      #
      # Structureness asks for the passage that explains the most of the piece by coming back. Its fitness is the
      # harmonic mean of how alike the places are and how much of the piece they cover, without the passage itself.
      # Wu and Yang take the best one of three to eight seconds, of eight to fifteen, and of more.
      #
      # Why they were chosen
      # Music says things more than once, and a recording that is heard anew each time doesn't. Auto-similarity gave
      # Shibata and others the meter of 97.5 songs in 100, where a model of rhythm alone had 87.7.
      # Here it tells written music from the same music with mistakes in it 84 times in 100. It only looks at one
      # distance at a time, so structureness is there for passages: written jazz had 0.35 for long ones, and what a
      # computer made up 0.14 at best.
      #
      # What is different
      # Shibata and others compare beats, and have the meter to find out. Here it is known, so measures are enough.
      # The passages of Müller and others may bend in time, as people play. Tabs don't. They also take the most
      # alike sixth of all places for the same, where this has a number for it.
      class SelfSimilarity
        extend T::Sig

        # Measures between the two at most.
        FURTHEST = 32

        # Measures in a passage.
        PASSAGES = T.let([1, 2, 3, 4, 6, 8, 12, 16].freeze, T::Array[Integer])

        # In seconds: what is short, middling and long.
        SHORT = T.let((3.0...8.0), T::Range[Float])
        MIDDLING = T.let((8.0...15.0), T::Range[Float])

        # Measures less alike than this aren't the same, and count against a passage.
        SAME = 0.4
        AGAINST = -2.0

        T::Sig::WithoutRuntime.sig { params(bars: Bars).void }
        def initialize(bars)
          @bars = bars
          @matrix = T.let(matrix, T::Array[T::Array[Float]])
        end

        T::Sig::WithoutRuntime.sig { returns(T::Hash[Symbol, Float]) }
        def answers
          lengths = PASSAGES.select { |length| length * 2 <= @bars.size }.group_by { |length|
            seconds = length * @bars.seconds
            next :short if seconds < SHORT.end

            seconds < MIDDLING.end ? :middling : :long
          }
          {
            auto_similarity: auto_similarity,
            short_structure: structure(lengths.fetch(:short, [])),
            middling_structure: structure(lengths.fetch(:middling, [])),
            long_structure: structure(lengths.fetch(:long, []))
          }
        end

        private

        # At the distance where it is highest.
        T::Sig::WithoutRuntime.sig { returns(Float) }
        def auto_similarity
          (1..[FURTHEST, @bars.size / 2].min)
            .map { |later|
              (0...@bars.size - later).sum(0.0) { |index| alike(index, index + later) } / (@bars.size - later)
            }
            .max ||
            0.0
        end

        # The most that a passage of one of these lengths explains.
        T::Sig::WithoutRuntime.sig { params(lengths: T::Array[Integer]).returns(Float) }
        def structure(lengths)
          lengths.flat_map { |length| (0..@bars.size - length).map { |from| fitness(from, length:) } }.max || 0.0
        end

        # How alike the places are that a passage comes back to, and how much of the piece they cover. That it
        # is like itself doesn't count.
        T::Sig::WithoutRuntime.sig { params(from: Integer, length: Integer).returns(Float) }
        def fitness(from, length:)
          total, times = places(from, length:)
          return 0.0 if times < 2

          likeness = (total - length) / (times * length)
          covered = (times - 1) * length.fdiv(@bars.size)
          likeness.positive? ? 2 * likeness * covered / (likeness + covered) : 0.0
        end

        # The places that are like a passage and don't overlap, chosen for the most in common: how much that is,
        # and how many there are.
        T::Sig::WithoutRuntime.sig { params(from: Integer, length: Integer).returns([Float, Integer]) }
        def places(from, length:)
          best = T.let([[0.0, 0]], T::Array[[Float, Integer]])
          (1..@bars.size).each do |stop|
            before = T.must(best[stop - 1])
            much, times = stop < length ? [0.0, 0] : T.must(best[stop - length])
            much += common(from, stop - length, length:) if stop >= length
            best << (stop >= length && much > before.first ? [much, times + 1] : before)
          end

          T.must(best.last)
        end

        T::Sig::WithoutRuntime.sig { params(one: Integer, other: Integer, length: Integer).returns(Float) }
        def common(one, other, length:)
          (0...length).sum(0.0) { |by| alike(one + by, other + by).then { |much| much < SAME ? AGAINST : much } }
        end

        T::Sig::WithoutRuntime.sig { params(one: Integer, other: Integer).returns(Float) }
        def alike(one, other) = T.must(@matrix[[one, other].max]).fetch([one, other].min)

        # Every measure and those before it.
        T::Sig::WithoutRuntime.sig { returns(T::Array[T::Array[Float]]) }
        def matrix
          pitches, lengths = [2, 1].map { |part|
            @bars.all.map { |bar| bar.notes.to_set { |note| [note.first, note[part]] } }
          }
          @bars.all.each_index.map do |one|
            (0..one).map { |other| (dice(T.must(pitches), one, other) + dice(T.must(lengths), one, other)) / 2 }
          end
        end

        T::Sig::WithoutRuntime.sig {
          params(sets: T::Array[T::Set[T.untyped]], one: Integer, other: Integer).returns(Float)
        }
        def dice(sets, one, other)
          mine, theirs = sets.fetch(one), sets.fetch(other)
          2.0 * (mine & theirs).size / (mine.size + theirs.size)
        end
      end
    end
  end
end
