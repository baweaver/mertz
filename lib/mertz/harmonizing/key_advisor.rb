# typed: strict
# frozen_string_literal: true

module Mertz
  module Harmonizing
    # How well a piece sits on the guitar in one key and tuning.
    class Placement < T::Struct
      extend T::Sig

      const :key, Theory::Key
      const :tuning, String
      const :semitones, Integer
      const :in_range, Float
      const :above_twelfth, Float
      const :open_basses, T::Array[Symbol]
      const :playable, Float
      const :effort, Float

      # Strings tuned away from standard. Retuning costs time on stage and leaves the player
      # with unfamiliar shapes.
      const :retuned, Integer

      # Times the share of notes in range.
      IN_RANGE = 4

      # Times the share of chords a hand can hold.
      PLAYABLE = 3

      # For each main bass note on an open string.
      OPEN_BASS = 0.35

      # Times the share of notes above the twelfth fret.
      HIGH_NOTES = 1.5

      # Times the cost of an average chord.
      EFFORT = 0.6

      # For each sharp or flat in the signature.
      ACCIDENTAL = 0.05
      RETUNED_STRING = 0.2

      # Higher is better.
      T::Sig::WithoutRuntime.sig { returns(Float) }
      def score
        total = IN_RANGE * in_range
        total += PLAYABLE * playable
        total += OPEN_BASS * open_basses.size
        total -= HIGH_NOTES * above_twelfth
        total -= EFFORT * effort
        total -= ACCIDENTAL * key.signature.abs
        total - RETUNED_STRING * retuned
      end

      T::Sig::WithoutRuntime.sig { returns(String) }
      def to_s
        moved = if semitones.zero?
          "as written"
        else
          "#{semitones.positive? ? "up" : "down"} #{semitones.abs} semitones"
        end

        "#{key}, #{tuning}, #{moved}"
      end
    end

    # Tries every key and the common tunings, and ranks them by range, open bass
    # strings and how easily the hand can hold what sounds.
    class KeyAdvisor
      extend T::Sig

      # How many moments to try on the fretboard.
      SAMPLE = 80
      # How many keys to report.
      SHOWN = 5

      # The three main bass notes of a key, in semitones above the tonic.
      MAIN_BASSES = T.let(
        {
          tonic: Theory::Interval[:unison].semitones,
          subdominant: Theory::Interval[:perfect_fourth].semitones,
          dominant: Theory::Interval[:perfect_fifth].semitones
        }.freeze,
        T::Hash[Symbol, Integer]
      )

      OCTAVES = T.let(
        [-3, -2, -1, 0, 1, 2].map { |octaves| octaves * OCTAVE }.freeze,
        T::Array[Integer]
      )

      # E5, on the top string
      TWELFTH_FRET = 76

      # The effort of a piece in which nothing can be held.
      HOPELESS = 9.0

      # What makes a key good, and what counts against it.

      T::Sig::WithoutRuntime.sig { returns(Theory::Key) }
      attr_reader :home

      T::Sig::WithoutRuntime.sig { params(score: Scores::Score, tunings: T::Array[String]).void }
      def initialize(score, tunings: %w[standard drop-d drop-d-g])
        @score = score
        @home = T.let(Theory::Key.of(score.notes, signature: T.must(score.bars.first).fifths), Theory::Key)
        @boards = T.let(tunings.map { |name| Guitar::Fretboard.new(tuning: name) }, T::Array[Guitar::Fretboard])
        @sonorities = T.let(sample, T::Array[T::Array[Integer]])
      end

      # The best tuning for each key, best key first.
      T::Sig::WithoutRuntime.sig { params(limit: Integer).returns(T::Array[Placement]) }
      def placements(limit: SHOWN)
        every = @boards.product((0...OCTAVE).to_a).map { |board, tonic| place(board, tonic:) }
        every
          .group_by(&:key)
          .values
          .map { |same| T.must(same.max_by(&:score)) }
          .max_by(limit, &:score)
      end

      private

      # Up to four notes at a time: the outer voices and whatever fits between them.
      T::Sig::WithoutRuntime.sig { returns(T::Array[T::Array[Integer]]) }
      def sample
        times = @score.onsets
        every = [times.size / SAMPLE, 1].max
        times.each_slice(every).map do |some|
          midis = @score.at(T.must(some.first)).map(&:midi).uniq.sort
          if midis.size <= Thinner::MOST_NOTES
            midis
          else
            midis.first(1) + T.must(midis[1..-2]).last(2) + midis.last(1)
          end
        end
      end

      T::Sig::WithoutRuntime.sig { params(board: Guitar::Fretboard, tonic: Integer).returns(Placement) }
      def place(board, tonic:)
        semitones = best_shift(board, tonic:)
        key = Theory::Key.new(tonic: Theory::Fifths.nearest(tonic, signature: @home.minor? ? 1 : 0), mode: @home.mode)
        held = held_shapes(board, semitones:)
        Placement.new(
          key:,
          tuning: board.tuning_name,
          semitones:,
          in_range: share_in_range(board, semitones:),
          above_twelfth: share_high(semitones),
          open_basses: open_basses(board, key:),
          playable: held.size.fdiv(@sonorities.size),
          effort: held.empty? ? HOPELESS : held.sum(&:cost).fdiv(held.size),
          retuned: retuned(board)
        )
      end

      # The easiest shape for each moment that a hand can hold in this key.
      T::Sig::WithoutRuntime.sig {
        params(board: Guitar::Fretboard, semitones: Integer).returns(T::Array[Guitar::Shape])
      }
      def held_shapes(board, semitones:)
        @sonorities.filter_map { |midis|
          board.grips(midis.map { |midi| midi + semitones }).first
        }
      end

      # The octave that keeps most notes in range and off the high frets.
      T::Sig::WithoutRuntime.sig { params(board: Guitar::Fretboard, tonic: Integer).returns(Integer) }
      def best_shift(board, tonic:)
        step = (tonic - @home.tonic_pc) % OCTAVE
        shifts = OCTAVES.map { |octave| step + octave }
        T.must(
          shifts.max_by { |shift|
            [share_in_range(board, semitones: shift).floor(2), -share_high(shift), -shift.abs]
          }
        )
      end

      T::Sig::WithoutRuntime.sig { params(board: Guitar::Fretboard).returns(Integer) }
      def retuned(board)
        board.open_strings.zip(Guitar::Fretboard::TUNINGS.fetch("standard")).count { |string, usual|
          string != usual
        }
      end

      T::Sig::WithoutRuntime.sig { params(board: Guitar::Fretboard, semitones: Integer).returns(Float) }
      def share_in_range(board, semitones:)
        @score.notes.count { |note|
          board.range.cover?(note.midi + semitones)
        } /
          @score.notes.size.to_f
      end

      T::Sig::WithoutRuntime.sig { params(semitones: Integer).returns(Float) }
      def share_high(semitones) = @score.notes.count { |note| note.midi + semitones > TWELFTH_FRET } /
        @score.notes.size.to_f

      # Which of the three main bass notes a key has on an open string.
      T::Sig::WithoutRuntime.sig { params(board: Guitar::Fretboard, key: Theory::Key).returns(T::Array[Symbol]) }
      def open_basses(board, key:)
        open = board.open_strings.first(Guitar::BASS_STRINGS).map { |midi| midi % OCTAVE }
        MAIN_BASSES
          .select { |_, up|
            open.include?((key.tonic_pc + up) % OCTAVE)
          }
          .keys
      end
    end
  end
end
