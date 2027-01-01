# typed: strict
# frozen_string_literal: true

module Mertz
  module Grading
    # How hard music is for the player it was written for, and so how hard it may be on a guitar.
    # An easy piece made hard is no fun, and a hard one made easy is an insult to it.
    #
    # It counts what there is to learn. In 40 piano pieces with a level in the Royal
    # Conservatory's syllabus of 2022, from Grieg's Waltz at 5 to Rachmaninoff's études, that
    # tells the level better than speed, stretches, leaps or the key do: to two thirds of a level,
    # and to one level in 35 of them. A figure that comes back in other chords is worth less than a
    # new one, and the same notes again hardly anything, which is why a slow piece made of one
    # arpeggio isn't hard, however many notes it has.
    class Demand
      extend T::Sig

      # What a note is worth in a figure that was played before, and in the same notes.
      SAME_FIGURE = 0.6
      SAME_NOTES = 0.1

      # Levels for no notes at all, and for each doubling of what there is to learn.
      BASE = -1.81
      PER_DOUBLING = 1.2
      LEVELS = T.let((1.0..11.0), T::Range[Float])

      # From the Conservatory's levels to ABRSM's grades, by pieces that both have.
      GRADE_PER_LEVEL = 0.78
      GRADE_BASE = 0.93

      # How hard three in four guitar pieces of a grade are for the hands at most, on the scale of
      # Grade#strain, in 299 pieces that examination boards have graded. Nothing is trimmed below the first of these, or let go beyond the second.
      STRAIN_BASE = 2.42
      STRAIN_PER_GRADE = 0.283

      # The same for nine in ten of them. More voices need more room, so a piece with LINES may be as
      # hard as this.
      VOICES_BASE = 2.91
      VOICES_PER_GRADE = 0.3
      CEILINGS = T.let((3.2..5.8), T::Range[Float])

      # From these ABRSM grades on, a guitar carries so many lines between the tune and the bass. A
      # hard piece has more voices to say, and to leave them out would make it easier than it deserves.
      LINES = T.let({8.5 => 2, 6.3 => 1}.freeze, T::Hash[Float, Integer])

      # Players read half a measure at a time.
      PARTS = 2

      # A figure is its rhythm, and whether each note goes up or down.
      Note = T.type_alias { [Integer, Integer] }

      T::Sig::WithoutRuntime.sig { params(song: Songs::Midi::Song).void }
      def initialize(song)
        @measures = T.let(song.measures, T::Array[Songs::Measure])
        @tracks = T.let(
          song.tracks.map { |track| track.map { |start, _, pitch| [start.round, pitch] }.sort },
          T::Array[T::Array[Note]]
        )
      end

      # In the Conservatory's levels, where 11 is a diploma.
      T::Sig::WithoutRuntime.sig { returns(Float) }
      def level
        (BASE + PER_DOUBLING * Math.log2([to_learn, 1.0].max)).clamp(LEVELS.begin, LEVELS.end)
      end

      # The same in ABRSM's grades.
      T::Sig::WithoutRuntime.sig { returns(Float) }
      def grade = GRADE_BASE + GRADE_PER_LEVEL * level

      # The most that a tab of it should ask of the hands.
      T::Sig::WithoutRuntime.sig { returns(Float) }
      def ceiling
        most = lines.positive? ? VOICES_BASE + VOICES_PER_GRADE * grade : STRAIN_BASE + STRAIN_PER_GRADE * grade
        most.clamp(CEILINGS.begin, CEILINGS.end)
      end

      # Voices between the tune and the bass that a tab of it should keep.
      T::Sig::WithoutRuntime.sig { returns(Integer) }
      def lines = LINES.find { |from, _| grade >= from }&.last || 0

      # Its notes, counting for less what was learned before.
      T::Sig::WithoutRuntime.sig { returns(Float) }
      def to_learn = @tracks.sum(0.0) { |track| new_in(track) }

      private

      T::Sig::WithoutRuntime.sig { params(track: T::Array[Note]).returns(Float) }
      def new_in(track)
        known = T.let(Set.new, T::Set[T::Array[T.untyped]])
        parts_of(track).sum(0.0) do |notes|
          first = T.must(notes.first).first
          exact = notes.map { |start, pitch| [start - first, pitch] }
          figure = figure_of(notes)
          worth = known.include?(exact) ? SAME_NOTES : known.include?(figure) ? SAME_FIGURE : 1.0
          known << exact << figure
          worth * notes.size
        end
      end

      T::Sig::WithoutRuntime.sig { params(notes: T::Array[Note]).returns(T::Array[Integer]) }
      def figure_of(notes)
        rhythm = notes.map { |start, _| start - T.must(notes.first).first }
        [*rhythm, *notes.each_cons(2).map { |one, other| T.must(one).last <=> T.must(other).last }]
      end

      # Half a measure each.
      T::Sig::WithoutRuntime.sig { params(track: T::Array[Note]).returns(T::Array[T::Array[Note]]) }
      def parts_of(track)
        at = 0
        track
          .group_by { |start, _|
            at += 1 while at < @measures.size - 1 && start >= T.must(@measures[at]).stop
            measure = T.must(@measures[at])
            [at, (start - measure.start) * PARTS / (measure.stop - measure.start)]
          }
          .values
      end
    end
  end
end
