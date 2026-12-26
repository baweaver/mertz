# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    class Smoothing
      # Chooses the notes that an accompaniment is free to choose, those that nobody heard, so that
      # each voice goes on from where it was. The rules are the old ones, which follow from how we
      # hear voices at all: a voice moves as little as it can, stays out of the way of others, has
      # more room the lower it lies, and doesn't run along with another in fifths or octaves.
      # https://doi.org/10.1525/mp.2001.19.1.1
      class VoiceLeading
        extend T::Sig

        # Where the bass and the voice in the middle may be.
        BASS = T.let((40..52), T::Range[Integer])
        MIDDLE = T.let((50..66), T::Range[Integer])

        # Semitones under the tune, and over the bass, where low notes need more.
        UNDER_TUNE = 3
        OVER_BASS = 7

        # What it costs a voice to move a semitone, to stay where it is while the chord goes on, to
        # come too close to another, and to run along with the tune in fifths or octaves.
        MOVE = 1.0
        STAY = 3.0
        CROWDED = 8.0
        PARALLEL = 5.0

        # What it costs the bass to have another note of the chord than its root.
        INVERTED = 3.0
        PERFECT = T.let([0, 7].freeze, T::Array[Integer])

        sig { params(tune: Spans).void }
        def initialize(tune)
          @tune = tune
          @middle = T.let(nil, T.nilable(Integer))
          @bass = T.let(nil, T.nilable([Integer, Integer]))
        end

        # The next note of the voice in the middle. chord has the names, the root first.
        sig { params(tick: Integer, chord: T::Array[Integer]).returns(Integer) }
        def middle(tick, chord:)
          sung = tune_at(tick)
          @middle = notes_in(MIDDLE, chord).min_by { |pitch|
            crowded = (sung && pitch > sung - UNDER_TUNE) || (@bass && pitch < @bass.last + OVER_BASS)
            moved(pitch, from: @middle || pitch + 1) + (crowded ? CROWDED : 0.0)
          } ||
            MIDDLE.begin
        end

        # The chord note under the one in the middle.
        sig { params(chord: T::Array[Integer]).returns(Integer) }
        def second(chord:)
          above = @middle || MIDDLE.end
          low = (@bass&.last || BASS.begin) + OVER_BASS
          notes_in((low...above - 2), chord).max || above
        end

        # The next note of the bass.
        sig { params(tick: Integer, chord: T::Array[Integer]).returns(Integer) }
        def bass(tick, chord:)
          sung = tune_at(tick)
          before, last = @bass
          pitch = notes_in(BASS, chord).min_by { |one|
            cost = one % OCTAVE == chord.first ? 0.0 : INVERTED
            cost += moved(one, from: last) / 2 if last
            cost + (parallel?(one, sung:, last:, before:) ? PARALLEL : 0.0)
          } ||
            BASS.begin
          heard_bass(tick, pitch)
          pitch
        end

        # What was heard, which the voices go on from.
        sig { params(tick: Integer, pitch: Integer).void }
        def heard_bass(tick, pitch)
          @bass = [tick, pitch]
        end

        sig { params(pitch: Integer).void }
        def heard_middle(pitch)
          @middle = pitch
        end

        private

        sig { params(range: T::Range[Integer], chord: T::Array[Integer]).returns(T::Array[Integer]) }
        def notes_in(range, chord) = range.select { |pitch| chord.include?(pitch % OCTAVE) }

        sig { params(pitch: Integer, from: Integer).returns(Float) }
        def moved(pitch, from:) = pitch == from ? STAY : MOVE * (pitch - from).abs

        sig { params(tick: Integer).returns(T.nilable(Integer)) }
        def tune_at(tick)
          index = (@tune.bsearch_index { |start, _, _| start > tick } || @tune.size) - 1
          @tune[index]&.last if index >= 0
        end

        # Whether bass and tune go the same way to a fifth or an octave from another one.
        sig do
          params(pitch: Integer, sung: T.nilable(Integer), last: T.nilable(Integer), before: T.nilable(Integer))
            .returns(T::Boolean)
        end
        def parallel?(pitch, sung:, last:, before:)
          earlier = tune_at(before) if before
          return false unless sung && last && earlier

          same_way = ((sung - earlier) * (pitch - last)).positive?
          same_way && (sung - pitch) % OCTAVE == (earlier - last) % OCTAVE && PERFECT.include?((sung - pitch) % OCTAVE)
        end
      end
    end
  end
end
