# typed: strict
# frozen_string_literal: true

module Mertz
  module Judging
    module Heuristics
      # How well a listener who hears a tune for the first time can tell what comes next.
      #
      # Sources
      # - M. Pearce, "The Construction and Evaluation of Statistical Models of Melodic Structure in Music
      #   Perception and Composition", 2005, whose model is IDyOM.
      # - B. Gold, M. Pearce and others, "Predictability and Uncertainty in the Pleasure of Music", 2019.
      #   https://pmc.ncbi.nlm.nih.gov/articles/PMC6867811
      #
      # Method
      # The model reads the tune note by note. For each it says how likely it was, going by what followed the
      # last few notes before: the longest context that it knows counts most, and gives some of its share to
      # the next shorter one, down to where everything is as likely. The share is the number of different
      # things that came after the context, next to how often it came, which is "escape method C". The
      # surprise of a note is -log2 of how likely it was, and the answer is the average.
      #
      # Why it was chosen
      # It is the one measurement here that was tested on what people feel. Pleasure was highest between what is
      # too plain and what makes no sense. A tune that takes in stray notes is on the far side. Since Musicality
      # gives nothing for more than half of the written pieces have, too plain doesn't win either.
      #
      # What is different
      # IDyOM leaves out of a shorter context what a longer one has already spoken for, and has no longest
      # context, so its numbers are others. It also knows a library of tunes. This only learns from the piece
      # itself, as its "short-term model" does, so that Mertz needs no library. It looks at intervals and at the
      # gaps between notes, and adds the two.
      class Expectation
        extend T::Sig

        # Notes that it remembers at most.
        ORDER = 5

        # What follows a context, and how often.
        Counts = T.type_alias { T::Hash[Integer, Integer] }

        T::Sig::WithoutRuntime.sig { params(bars: Bars).void }
        def initialize(bars)
          moves = bars.tune.each_cons(2).map { |one, other|
            [T.must(other).last - T.must(one).last, T.must(other).first - T.must(one).first]
          }
          @lines = T.let(moves.transpose, T::Array[T::Array[Integer]])
        end

        T::Sig::WithoutRuntime.sig { returns(T::Hash[Symbol, Float]) }
        def answers = {expectation: -@lines.sum(0.0) { |line| surprise(line) }}

        private

        # In bits, for each note.
        T::Sig::WithoutRuntime.sig { params(line: T::Array[Integer]).returns(Float) }
        def surprise(line)
          known = T.let(Hash.new { |hash, context| hash[context] = Hash.new(0) }, T::Hash[T::Array[Integer], Counts])
          kinds = line.uniq.size
          line.each_with_index.sum(0.0) { |event, index|
            contexts = (0..[ORDER, index].min).map { |order| line[index - order, order] || [] }
            likely = contexts.reduce(1.fdiv(kinds)) { |shorter, context|
              blend(known.fetch(context, {}), event, shorter:)
            }
            contexts.each { |context| T.must(known[context])[event] = known.fetch(context).fetch(event, 0) + 1 }
            -Math.log2(likely)
          } /
            line.size
        end

        # How likely it is after a context, together with what a shorter one says.
        T::Sig::WithoutRuntime.sig { params(counts: Counts, event: Integer, shorter: Float).returns(Float) }
        def blend(counts, event, shorter:)
          return shorter if counts.empty?

          all, kinds = counts.values.sum, counts.size
          (counts.fetch(event, 0) + kinds * shorter) / (all + kinds)
        end
      end
    end
  end
end
