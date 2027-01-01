# typed: strict
# frozen_string_literal: true

module Mertz
  module Judging
    module Heuristics
      # Whether the notes belong to one scale.
      #
      # Sources
      # - H.-W. Dong and others, "MusPy: A Toolkit for Symbolic Music Generation", 2020, whose Python this
      #   follows. https://arxiv.org/abs/2008.01951
      # - It is from O. Mogren, "C-RNN-GAN", 2016, who called it scale consistency.
      #   https://arxiv.org/abs/1611.09904
      #
      # Method
      # For each of the twelve notes a scale can start on, in major and in minor, it counts the share of the
      # notes that are in it. The highest share is the answer.
      #
      # Why it was chosen
      # Wrong notes are the first thing one suspects when a tab sounds off, and this is the usual way to look for
      # them. It can't tell written music from wrong octaves,
      # which are in the scale too, so it counts for next to nothing.
      class Scales
        extend T::Sig

        # Steps from the first note. A natural minor scale has the notes of a major one, so each is counted once.
        SCALE = T.let([0, 2, 4, 5, 7, 9, 11].freeze, T::Array[Integer])

        T::Sig::WithoutRuntime.sig { params(bars: Bars).void }
        def initialize(bars)
          @names = T.let(
            bars.all.flat_map(&:notes).map { |note| note.last % OCTAVE }.tally,
            T::Hash[Integer, Integer]
          )
        end

        T::Sig::WithoutRuntime.sig { returns(T::Hash[Symbol, Float]) }
        def answers
          most = (0...OCTAVE).map { |first| SCALE.sum { |step| @names.fetch((first + step) % OCTAVE, 0) } }.max
          {scale_consistency: most.to_i.fdiv(@names.values.sum)}
        end
      end
    end
  end
end
