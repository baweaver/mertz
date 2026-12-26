# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    class Smoothing
      # A tune that can be sung: in steps, in one register, and joined up. The names of its notes
      # stay as they were heard.
      class TuneLine
        extend T::Sig

        # Octaves that a note may be moved by.
        OCTAVES = T.let([-1, 0, 1].freeze, T::Array[Integer])

        # What a semitone from the note before costs, and one from the middle of the tune nearby.
        # Moving a note costs this much, and less with more freedom.
        MOVE = 1.0
        AWAY = 0.35
        DISPLACED = 9.0

        # What it costs that a step up becomes one down, or the other way round.
        TURNED = 5.0

        # What a semitone costs between two phrases, where a leap breaks no line.
        NEW_PHRASE = 0.5

        # A tune that sinks this far below its usual place is lost among the others. What each
        # further semitone costs.
        SINKS = 7
        LOST = 1.5

        # Notes on each side that make up the middle.
        NEARBY = 12

        # A note that is this far from both its neighbors, and no longer than a beat, belongs to
        # another voice. With no freedom it would have to be an octave further.
        FAR = 7

        # So many times is a figure, and not another voice.
        COMES_BACK = 3

        # In ticks: the longest gap that is closed with full freedom.
        CLOSED = T.let(2 * BEAT, Integer)

        sig { params(notes: Spans, freedom: Float, measures: T::Array[Measure]).void }
        def initialize(notes, freedom:, measures:)
          @notes = notes
          @breaths = T.let(Breaths.new(notes, measures:).starts.to_set, T::Set[Integer])
          @freedom = freedom
        end

        # The tune, and the notes that turned out to be something else.
        sig { returns([Spans, Spans]) }
        def call
          line = settled(@notes)
          spare = strangers(line)
          [joined(settled(line - spare)), spare]
        end

        private

        # Each note in the octave that makes the smoothest line of all.
        sig { params(notes: Spans).returns(Spans) }
        def settled(notes)
          return notes if notes.size < 2

          middles = middles_of(notes)
          paths = T.let(
            OCTAVES.to_h { |octave| [octave, [cost(notes, 0, octave:, middles:), [octave]]] },
            T::Hash[Integer, [Float, T::Array[Integer]]]
          )
          (1...notes.size).each { |index| paths = onward(paths, notes:, index:, middles:) }
          best = T.must(paths.values.min_by(&:first)).last
          notes.zip(best).map { |(start, stop, pitch), octave| [start, stop, pitch + OCTAVE * T.must(octave)] }
        end

        sig do
          params(
            paths: T::Hash[Integer, [Float, T::Array[Integer]]],
            notes: Spans,
            index: Integer,
            middles: T::Array[Integer]
          )
            .returns(T::Hash[Integer, [Float, T::Array[Integer]]])
        end
        def onward(paths, notes:, index:, middles:)
          before, here = T.must(notes[index - 1]).last, T.must(notes[index]).last
          new = @breaths.include?(T.must(notes[index]).first)
          OCTAVES.to_h do |octave|
            total, line = T.must(
              paths
                .map { |from, (sum, found)|
                  move = here + OCTAVE * octave - before - OCTAVE * from
                  turned = !new && ((here - before) * move).negative?
                  [sum + (new ? NEW_PHRASE : MOVE) * move.abs + (turned ? TURNED : 0.0), found]
                }
                .min_by(&:first)
            )
            [octave, [total + cost(notes, index, octave:, middles:), [*line, octave]]]
          end
        end

        sig { params(notes: Spans, index: Integer, octave: Integer, middles: T::Array[Integer]).returns(Float) }
        def cost(notes, index, octave:, middles:)
          pitch = T.must(notes[index]).last + OCTAVE * octave
          displaced = octave.zero? ? 0.0 : DISPLACED * (1 - @freedom)
          sunk = [usual_place - SINKS - pitch, 0].max
          displaced + @freedom * (AWAY * (pitch - T.must(middles[index])).abs + LOST * sunk)
        end

        # The middle of the whole tune.
        sig { returns(Integer) }
        def usual_place
          @usual_place ||= T.let(
            @notes.map(&:last).sort.then { |pitches| pitches[pitches.size / 2] },
            T.nilable(Integer)
          )
        end

        sig { params(notes: Spans).returns(T::Array[Integer]) }
        def middles_of(notes)
          notes.each_index.map do |index|
            near = T.must(notes[[index - NEARBY, 0].max..index + NEARBY]).map(&:last).sort
            T.must(near[near.size / 2])
          end
        end

        # Notes that jump out of the line and back.
        sig { params(line: Spans).returns(Spans) }
        def strangers(line)
          far = FAR + OCTAVE * (1 - @freedom)
          line.each_cons(3).filter_map do |before, note, after|
            start, _, pitch = T.must(note)
            away, back = pitch - T.must(before).last, T.must(after).last - pitch
            short = T.must(after).first - start <= BEAT
            if short &&
                !known?([T.must(before), T.must(note), T.must(after)]) &&
                [away.abs, back.abs].min > far &&
                away.positive? != back.positive?
              note
            end
          end
        end

        # Whether a turn comes back often enough to be what the song is known by.
        sig { params(turn: Spans).returns(T::Boolean) }
        def known?(turn)
          @turns ||= T.let(
            @notes.each_cons(turn.size).map { |notes| names_of(notes) }.tally,
            T.nilable(T::Hash[T::Array[Integer], Integer])
          )
          @turns.fetch(names_of(turn), 0) >= COMES_BACK
        end

        sig { params(notes: Spans).returns(T::Array[Integer]) }
        def names_of(notes) = notes.map { |_, _, pitch| pitch % OCTAVE }

        # One voice sings one note at a time, and goes from each to the next.
        sig { params(line: Spans).returns(Spans) }
        def joined(line)
          line.zip(line.drop(1)).map do |(start, stop, pitch), following|
            coming = following&.first
            gap = coming ? coming - stop : 0
            [start, coming && gap <= CLOSED * @freedom ? coming : stop, pitch]
          end
        end
      end
    end
  end
end
