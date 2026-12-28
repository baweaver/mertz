# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Piano
      # A first plan for a piano score, to edit. It guesses which tracks belong to which
      # hand, picks a key with open strings in the bass, and starts a section wherever the
      # tempo changes. Which octave suits a phrase is left to the person.
      class PlanDraft
        extend T::Sig

        SHIFTS = T.let(-5..6, T::Range[Integer])

        # What a key is worth: for the keynote or its fifth on an open bass string, for the
        # keynote on the lowest one, and against each semitone the music has to move.
        OPEN_BASS = 5
        LOW_KEYNOTE = 8
        MOVED = 3
        FIFTH = 7

        # Notes at a moment, on average, that make a section chords.
        CHORDS = 2.5

        NOTES = 3
        NOTES_WHEN_LOUD = 4

        HEADER = <<~TEXT
          # How Mertz arranges this song. Change what you like and run it again. The same plan
          # always gives the same tab.
          #
          # difficulty the hardest it may be, from 1 to 10. Leave it out for no limit.
          # highlights measures that may be harder, such as 45-52, because they matter most
          # sections   each lasts until the next one starts. from is measure.beat, so 12.1.5
          #            is measure 12, beat 1 and a half.
          #   texture  chords, arpeggio or toccata (the hands taking turns)
          #   octave   moves the tune, so change it only between phrases
          #   notes    the most notes in a chord
          #   full     true for loud chords that reach down to the open strings
          #   bpm      quarter notes per minute. Add bpm_at_end to speed up or slow down
          # bells      low chords to play as a single bass, such as [45.1, 46.1]
          # cues       such as {at: 14.1, dynamic: mf, words: Agitato}
        TEXT

        # It picks the tuning and the semitones to move by, unless they are given.
        sig do
          params(
            song: Songs::Midi::Song,
            title: String,
            difficulty: T.nilable(Integer),
            tuning: T.nilable(String),
            transpose: T.nilable(Integer)
          )
            .void
        end
        def initialize(song, title:, difficulty: nil, tuning: nil, transpose: nil)
          @difficulty = difficulty
          @song = song
          @title = title
          right, left = hands
          @right = T.let(right, T::Array[Integer])
          @left = T.let(left, T::Array[Integer])
          tuning, transpose = best_setting(
            tunings: tuning ? [tuning] : Guitar::USUAL_TUNINGS,
            shifts: transpose ? [transpose] : SHIFTS.to_a
          )
          @tuning = T.let(tuning, String)
          @transpose = T.let(transpose, Integer)
        end

        # The plan as a file, with a note about each setting.
        sig { returns(String) }
        def to_s
          fields = {
            "title" => @title,
            "tuning" => @tuning,
            "transpose" => @transpose,
            "difficulty" => @difficulty,
            "pickup" => @song.pickup.fdiv(BEAT),
            "right" => @right,
            "left" => @left,
            "sections" => sections,
            "bells" => [],
            "cues" => cues
          }
          HEADER + YAML.dump(fields.compact)
        end

        private

        # The tracks of the right hand and the left. Scores list one hand after the other,
        # with as many voices each, and the right hand lies higher.
        sig { returns([T::Array[Integer], T::Array[Integer]]) }
        def hands
          used = @song.tracks.each_index.reject { |track| T.must(@song.tracks[track]).empty? }
          raise Error, "a plan needs a score with each hand on its own track" if used.size < 2

          half = (used.size + 1) / 2
          one, other = used.first(half), used.drop(half)
          height(one) >= height(other) ? [one, other] : [other, one]
        end

        # How high some tracks lie, on average.
        sig { params(tracks: T::Array[Integer]).returns(Float) }
        def height(tracks)
          pitches = tracks.flat_map { |track| T.must(@song.tracks[track]).map(&:last) }
          pitches.sum.fdiv(pitches.size)
        end

        # The tuning and key that suit the bass best, without moving the music far.
        sig { params(tunings: T::Array[String], shifts: T::Array[Integer]).returns([String, Integer]) }
        def best_setting(tunings:, shifts:)
          tonic = Theory::Key.from_weights(weights).tonic_pc
          settings = tunings.product(shifts)
          T.must(
            settings.max_by { |tuning, shift|
              open_basses(tuning, tonic: tonic + shift) - MOVED * shift.abs
            }
          )
        end

        # What the open bass strings are worth in a key.
        sig { params(tuning: String, tonic: Integer).returns(Integer) }
        def open_basses(tuning, tonic:)
          open = Guitar::Fretboard.parse_tuning(tuning).first(Guitar::BASS_STRINGS).map { |pitch| pitch % OCTAVE }
          wanted = [tonic % OCTAVE, (tonic + FIFTH) % OCTAVE]
          OPEN_BASS * (wanted & open).size + (open.first == wanted.first ? LOW_KEYNOTE : 0)
        end

        # How long each pitch class sounds.
        sig { returns(T::Array[Float]) }
        def weights
          totals = Array.new(OCTAVE, 0.0)
          @song.notes.each { |start, stop, pitch| totals[pitch % OCTAVE] += stop - start }
          totals
        end

        # A new section wherever the tempo changes, or chords get loud or quiet.
        sig { returns(T::Array[T::Hash[String, T.untyped]]) }
        def sections
          stretches = split.chunk_while { |one, other| one.drop(1) == other.drop(1) }
          stretches.map do |same|
            ticks = same.flat_map(&:first)
            _, bpm, texture, full = T.must(same.first)
            {
              "from" => score.place_of(T.must(ticks.first)),
              "texture" => texture,
              "octave" => octave(ticks),
              "notes" => full ? NOTES_WHEN_LOUD : NOTES,
              "full" => full,
              "bpm" => bpm.round
            }
          end
        end

        # Stretches of one tempo and loudness: their ticks, tempo, texture, and whether they
        # are loud chords.
        sig { returns(T::Array[[T::Array[Integer], Float, String, T::Boolean]]) }
        def split
          starts = [*@song.tempos.map { |tick, _| tick.round }, *dynamics.map(&:first)].uniq.sort
          pieces = score.ticks.slice_when { |one, other|
            starts.any? { |start| start > one && start <= other }
          }
          pieces.map do |ticks|
            first = ticks.first
            texture = texture(ticks)
            [ticks, tempo_at(first), texture, texture == "chords" && loud?(first)]
          end
        end

        sig { params(tick: Integer).returns(Float) }
        def tempo_at(tick)
          T.must(@song.tempos.reverse_each.find { |start, _| start.round <= tick }).last
        end

        sig { returns(T::Array[Songs::Dynamics::Change]) }
        def dynamics = @song.dynamics_of(among: @right)

        sig { params(tick: Integer).returns(T::Boolean) }
        def loud?(tick)
          name = dynamics.reverse_each.find { |start, _| start <= tick }&.last
          Songs::Dynamics::LOUD.include?(name)
        end

        # Some scores have a dynamic after the last note.
        sig { returns(T::Array[T::Hash[String, String]]) }
        def cues
          dynamics.select { |tick, _| tick < score.finish }.map { |tick, name|
            {"at" => score.place_of(tick), "dynamic" => name}
          }
        end

        sig { returns(TwoHands) }
        def score = @score ||= T.let(
          TwoHands.new(@song, right: @right, left: @left),
          T.nilable(TwoHands)
        )

        sig { params(ticks: T::Array[Integer]).returns(String) }
        def texture(ticks)
          struck = ticks.sum { |tick|
            score.right.fetch(tick, []).size + score.left.fetch(tick, []).size
          }
          struck >= CHORDS * ticks.size ? "chords" : "arpeggio"
        end

        # As written, or as far down as it takes to stay off the highest frets.
        sig { params(ticks: T::Array[Integer]).returns(Integer) }
        def octave(ticks)
          highest = T.must(Guitar::Fretboard.parse_tuning(@tuning).last) + Guitar::Hand::LAST_EASY_FRET
          top = ticks.flat_map { |tick| score.right.fetch(tick, []) }.max
          over = top ? top + @transpose - highest : 0
          over.positive? ? -(over.fdiv(OCTAVE).ceil) : 0
        end
      end
    end
  end
end
