# typed: strict
# frozen_string_literal: true

module Mertz
  module Judging
    module Heuristics
      # How clear the keys and the chords are.
      #
      # Source
      # - S.-L. Wu and Y.-H. Yang, "The Jazz Transformer on the Front Line", 2020.
      #   https://arxiv.org/abs/2008.01307
      #
      # Method
      # The entropy of the note names says how evenly they are spread over the twelve, in bits: for each measure,
      # and for each four. The irregularity of the chords is how many different threes in a row there are,
      # for all the threes in the piece. All three are turned around, so that more is better.
      #
      # Why they were chosen
      # In written jazz the entropy was 1.94 for a measure and 2.87 for four, and at least 2.17 and 2.91 in what a
      # computer made up. Chords came in familiar threes 60 times in 100, against 27 at best. Here only the chords
      # tell anything. A note in the wrong octave has the same name, so
      # the entropy is weighed at next to nothing.
      #
      # What is different
      # The entropy is as in their own code, https://github.com/slSeanWU/MusDr, for all measures that follow each
      # other. They read the chords from the score. Here a chord is the major or minor one that has the most of
      # the sound in half a measure.
      class Harmonies
        extend T::Sig

        # Measures that are counted together.
        FEW = 1
        MANY = 4

        # Major and minor.
        CHORDS = T.let([[0, 4, 7], [0, 3, 7]].freeze, T::Array[T::Array[Integer]])

        # Chords in a row.
        THREE = 3

        T::Sig::WithoutRuntime.sig { params(bars: Bars).void }
        def initialize(bars)
          @bars = bars
        end

        T::Sig::WithoutRuntime.sig { returns(T::Hash[Symbol, Float]) }
        def answers
          {
            pitch_clarity: -entropy(FEW),
            key_clarity: -entropy(MANY),
            familiar_chords: familiar_chords
          }
        end

        private

        T::Sig::WithoutRuntime.sig { params(measures: Integer).returns(Float) }
        def entropy(measures)
          parts = @bars.all.each_cons([measures, @bars.size].min).map { |some|
            some.flat_map(&:notes).map { |note| note.last % OCTAVE }.tally.values
          }
          parts.sum(0.0) { |counts|
            -counts.sum(0.0) { |count| count.fdiv(counts.sum).then { |share| share * Math.log2(share) } }
          } /
            parts.size
        end

        # The share of the threes that were there already.
        T::Sig::WithoutRuntime.sig { returns(Float) }
        def familiar_chords
          threes = chords.each_cons(THREE).to_a
          1 - threes.uniq.size.fdiv([threes.size, 1].max)
        end

        # The chord of each half of a measure, as a root and a kind, where it is another than before.
        T::Sig::WithoutRuntime.sig { returns(T::Array[[Integer, Integer]]) }
        def chords
          halves = @bars.all.flat_map { |bar| bar.notes.partition { |start, _, _| start * 2 < bar.length } }
          halves
            .reject(&:empty?)
            .map { |notes| chord(notes) }
            .chunk_while { |one, other| one == other }
            .map { |same| T.must(same.first) }
        end

        # The one that has the most of the sound. Of two that have as much, the first.
        T::Sig::WithoutRuntime.sig { params(notes: T::Array[Bars::Sound]).returns([Integer, Integer]) }
        def chord(notes)
          sound = notes.each_with_object(Hash.new(0)) { |(_, length, pitch), all| all[pitch % OCTAVE] += length }
          found = (0...OCTAVE).to_a.product(CHORDS.each_index.to_a).max_by { |root, kind|
            [CHORDS.fetch(kind.to_i).sum { |step| sound[(root.to_i + step) % OCTAVE] }, -root.to_i, -kind.to_i]
          }
          [T.must(found).first.to_i, T.must(found).last.to_i]
        end
      end
    end
  end
end
