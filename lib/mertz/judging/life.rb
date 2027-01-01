# typed: strict
# frozen_string_literal: true

module Mertz
  module Judging
    # Whether music lives, which only its phrases and the whole of it can tell.
    #
    # Method
    # It is cut into phrases where the tune breathes, and each is held against those around it. How far apart they
    # are in how busy they are is the contrast. Harmony is how many different notes a beat has. Variety is how
    # seldom a measure has the very rhythm of the last one.
    #
    # Why it is like this
    # Every other question looks from one note to the next, or for what comes back, and is content with music that is
    # smooth and always the same. We put one figure under whole pieces, in one register, and Musicality could not tell
    # them from the originals: 83 and 82. When Mertz rewrote songs so as to please it, they got 84 and sounded
    # worse than what they were made from, which got 36. The three questions were chosen with that verdict in view, one
    # listener's on versions of 13 songs. They put all 13 the right way round, and the whole score, which counts
    # mistakes too, 9. On versions that Mertz made of the same songs a little later the score only managed 5, so it
    # finds what is flat and what is wrong, and can't tell which of two good arrangements is better.
    class Life
      extend T::Sig

      # A phrase needs this many moments, and a piece this many phrases.
      MOMENTS = 3
      PHRASES = 3

      # In seconds: the shortest that a phrase is taken for.
      SHORTEST = 0.5

      # Added to notes a second, so that silence has a logarithm.
      SOME = 0.5

      T::Sig::WithoutRuntime.sig { params(moments: Oddities::Moments, tune: T::Array[Span]).void }
      def initialize(moments, tune:)
        @moments = moments
        @tune = tune
      end

      # Nothing for a piece with too few phrases to compare.
      T::Sig::WithoutRuntime.sig { returns(T::Hash[Symbol, Float]) }
      def answers
        return {} if phrases.size < PHRASES

        {contrast: contrast, harmony: harmony, variety: variety}
      end

      private

      T::Sig::WithoutRuntime.sig { returns(T::Array[Oddities::Moments]) }
      def phrases
        @phrases ||= T.let(
          begin
            measures = @moments.map(&:measure).uniq(&:start).sort_by(&:start)
            starts = Voices::Breaths.new(@tune, measures:).starts.to_set
            found = @moments.slice_when { |_, following| starts.include?(following.tick) }
            found.select { |phrase| phrase.size >= MOMENTS }
          end,
          T.nilable(T::Array[Oddities::Moments])
        )
      end

      # How far the phrases are from each other in how much goes on under the tune, in doublings.
      T::Sig::WithoutRuntime.sig { returns(Float) }
      def contrast
        busy = phrases.map { |phrase|
          seconds = T.must(phrase.last).seconds - T.must(phrase.first).seconds
          Math.log2(phrase.sum { |one| one.notes.count { |note| !note.tune } } / [seconds, SHORTEST].max + SOME)
        }
        middle = average(busy)
        Math.sqrt(average(busy.map { |one| (one - middle) ** 2 }))
      end

      T::Sig::WithoutRuntime.sig { returns(Float) }
      def harmony
        # Quarter notes from the barline, also where a beat is a dotted one. What this counts for was found with those.
        beats = @moments.group_by { |one| [one.measure.start, (one.tick - one.measure.start) / BEAT] }.values
        average(
          beats.map { |inside|
            inside.flat_map { |one| one.notes.map { |note| note.pitch % OCTAVE } }.uniq.size.to_f
          }
        )
      end

      # The share of the measures whose accompaniment isn't struck when that of the last one was.
      T::Sig::WithoutRuntime.sig { returns(Float) }
      def variety
        rhythms = @moments.group_by { |one| one.measure.start }.map { |start, inside|
          inside.reject { |one| one.notes.all?(&:tune) }.map { |one| one.tick - start }
        }
        pairs = Common::Neighbors.in(rhythms)
        pairs.count { |one, other| one != other }.fdiv([pairs.size, 1].max)
      end

      T::Sig::WithoutRuntime.sig { params(list: T::Array[Float]).returns(Float) }
      def average(list) = list.sum(0.0) / [list.size, 1].max
    end
  end
end
