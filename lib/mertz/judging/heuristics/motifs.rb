# typed: strict
# frozen_string_literal: true

module Mertz
  module Judging
    module Heuristics
      # Whether the tune is made of a few ideas.
      #
      # Sources
      # - D. Temperley, "Melodic Pattern Repetition and Efficient Encoding: A Corpus Study", 2024.
      #   https://doi.org/10.18061/emr.v18i2.9289
      # - E. Nakamura and K. Yoshii, "Musical Rhythm Transcription Based on Bayesian Piece-Specific Score Models
      #   Capturing Repetitions", 2019. https://arxiv.org/abs/1908.06969
      #
      # Method
      # The tune of a measure is written down as the place of each note and how far it is above the first. The answer
      # is the share of the measures whose tune comes again, at any height. The same is asked of the places alone,
      # which is the rhythm. A measure with fewer than three notes has no idea of its own.
      #
      # Why it was chosen
      # Temperley found, in themes and folk songs, that a pattern of intervals comes back in the same place of its
      # measure, and that it has several of them. So a shape that comes back elsewhere, or that is only one interval,
      # says less. In half of the written arrangements six measures in ten have a tune that comes again.
      #
      # What is different
      # Temperley asks how likely patterns are to be repeated. The share of the measures is our own way to count.
      class Motifs
        extend T::Sig

        # With fewer notes a measure has no idea.
        FEWEST = 3

        T::Sig::WithoutRuntime.sig { params(bars: Bars).void }
        def initialize(bars)
          @tunes = T.let(
            bars.all.map(&:tune).reject(&:empty?),
            T::Array[T::Array[Bars::Sound]]
          )
        end

        T::Sig::WithoutRuntime.sig { returns(T::Hash[Symbol, Float]) }
        def answers
          ideas = @tunes.select { |notes| notes.size >= FEWEST }.map { |notes|
            first = T.must(notes.first).last
            notes.map { |place, _, pitch| [place, pitch - first] }
          }
          {motifs_in_place: back(ideas), tune_rhythms: back(@tunes.map { |notes| notes.map(&:first) })}
        end

        private

        # The share that comes more than once.
        T::Sig::WithoutRuntime.sig { params(list: T::Array[T.untyped]).returns(Float) }
        def back(list)
          times = list.tally
          list.count { |one| times.fetch(one) > 1 }.fdiv([list.size, 1].max)
        end
      end
    end
  end
end
