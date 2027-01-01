# typed: strict
# frozen_string_literal: true

module Mertz
  module Voices
    # A hand that rocks between two chords while the other one sings under it, as in the middle of Rachmaninoff's
    # Élégie, Op. 3 No. 1. It goes no faster than two to a beat, and its highest notes may lie only a step apart, so it
    # looks like a slow tune to BrokenChords. But no tune goes there and back, and there and back again, in chords.
    #
    # One note that goes back and forth may well be the tune, as it is over many basses for guitar, so it has to be
    # chords. What sings has to be a line, and not the chords or the broken chord of another accompaniment.
    module RockingChords
      extend T::Sig

      # There and back, twice. A hand that does something else for no longer than that goes on rocking.
      ROUND = 4

      # Moments that it lasts at least, as for a broken chord.
      RUN = 6

      # In ticks: how soon each one follows the last.
      PACE = T.let(BEAT / 2, Integer)

      # The notes of a chord.
      FEWEST = 2

      # The share of the notes under it that are struck by themselves or in octaves. Under the Élégie it is all of them,
      # and where the other hand has chords, as in Grieg's "Homeward", it is none.
      ALONE = 0.8

      # Moments that follow each other, each with its notes.
      Run = T.type_alias { T::Array[T::Array[Span]] }

      # The short notes of each moment, for as long as a hand rocks. notes come in order of time.
      T::Sig::WithoutRuntime.sig { params(notes: T::Array[Span]).returns(T::Array[Run]) }
      def self.in(notes)
        moments = notes.group_by(&:first).values.select { |moment| moment.size >= FEWEST }
        steady = moments.slice_when { |one, other| start_of(other) - start_of(one) > PACE }
        steady.flat_map { |run| rocking_in(run) }.select { |run| run.size >= RUN }
      end

      # Whether these notes are a line that somebody could sing: one at a time, now and then by step, and more than two
      # that take turns.
      T::Sig::WithoutRuntime.sig { params(notes: T::Array[Span]).returns(T::Boolean) }
      def self.line?(notes)
        struck = notes.group_by(&:first).values.map { |moment| moment.map(&:last) }
        alone = struck.count { |pitches| pitches.map { |pitch| pitch % OCTAVE }.uniq.one? }
        tops = struck.map { |pitches| T.must(pitches.max) }
        alone >= ALONE *
          struck.size &&
          tops.map { |pitch| pitch % OCTAVE }.uniq.size >= StillTop::DIFFERENT &&
          steps(tops) > StillTop::STEPS_ABOVE
      end

      # From the first time that it goes there and back to the last one, unless it stops for long.
      T::Sig::WithoutRuntime.sig { params(run: Run).returns(T::Array[Run]) }
      def self.rocking_in(run)
        chords = run.map { |moment| moment.map(&:last) }
        rounds = (0..run.size - ROUND).select { |at| round?(T.must(chords[at, ROUND])) }
        stretches = rounds.slice_when { |one, other| other - one > 2 * ROUND }
        stretches.map { |places| T.must(run[places.first...(places.last + ROUND)]) }
      end

      T::Sig::WithoutRuntime.sig { params(chords: T::Array[T::Array[Integer]]).returns(T::Boolean) }
      def self.round?(chords)
        one, other = chords
        one != other && chords == [one, other, one, other]
      end

      T::Sig::WithoutRuntime.sig { params(moment: T::Array[Span]).returns(Integer) }
      def self.start_of(moment) = moment.fetch(0).first

      # The share of the moves of a line that are steps.
      T::Sig::WithoutRuntime.sig { params(pitches: T::Array[Integer]).returns(Float) }
      def self.steps(pitches)
        moves = Common::Neighbors.in(pitches).map { |one, other| (other - one).abs }.reject(&:zero?)
        moves.empty? ? 0.0 : moves.count { |move| move <= StillTop::STEP }.fdiv(moves.size)
      end
    end
  end
end
