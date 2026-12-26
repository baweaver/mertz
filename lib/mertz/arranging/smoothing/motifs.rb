# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    class Smoothing
      # Plays a phrase that comes back the way it was played the first time. Nothing tells
      # written music from heard music as surely: three in four shapes of a written tune come
      # back, and one in six of a heard one, since no two hearings are alike.
      class Motifs
        extend T::Sig

        # The share of its notes that a measure needs in common with an earlier one to be the
        # same, with no freedom and with all of it.
        CLOSEST = 0.95
        LOOSEST = 0.75

        # A measure with fewer notes says too little.
        FEWEST = 3

        # A note, as its place in the measure and its name.
        Mark = T.type_alias { [Integer, Integer] }

        sig { params(tune: Spans, measures: T::Array[Measure], freedom: Float).void }
        def initialize(tune, measures:, freedom:)
          @tune = tune
          @measures = measures
          @needed = T.let(CLOSEST + (LOOSEST - CLOSEST) * freedom, Float)
        end

        sig { returns(Spans) }
        def call
          known = T.let([], T::Array[[Integer, Spans]])
          @measures.flat_map do |measure|
            length = measure.stop - measure.start
            notes = inside(measure)
            _, earlier = known.find { |long, one| long == length && same?(notes, one) }
            known << [length, notes] if earlier.nil? && notes.size >= FEWEST
            moved(earlier || notes, like: notes, by: measure.start)
          end
        end

        private

        # In ticks from the start of the measure.
        sig { params(measure: Measure).returns(Spans) }
        def inside(measure)
          inside = @tune.select { |start, _, _| measure.include?(start) }
          inside.map { |start, stop, pitch| [start - measure.start, stop - measure.start, pitch] }
        end

        sig { params(notes: Spans, earlier: Spans).returns(T::Boolean) }
        def same?(notes, earlier)
          return false if notes.size < FEWEST

          one, other = [notes, earlier].map { |spans| spans.map { |start, _, pitch| [start, pitch % OCTAVE] } }
          (T.must(one) & T.must(other)).size >= @needed * [notes.size, earlier.size].max
        end

        # In the octave of the notes that it stands for.
        sig { params(notes: Spans, like: Spans, by: Integer).returns(Spans) }
        def moved(notes, like:, by:)
          return [] if notes.empty?

          middle, wanted = [notes, like].map { |spans| spans.sum(0.0) { |_, _, pitch| pitch } / spans.size }
          shift = ((T.must(wanted) - T.must(middle)) / OCTAVE).round * OCTAVE
          notes.map { |start, stop, pitch| [start + by, stop + by, pitch + shift] }
        end
      end
    end
  end
end
