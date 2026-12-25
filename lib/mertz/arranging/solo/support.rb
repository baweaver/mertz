# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Solo
      # What lies under a tune: a bass that rings until the next one, and a few notes between.
      class Support
        extend T::Sig

        # A bass that starts higher than this is part of the accompaniment.
        BASS_BELOW = 64

        # The fewest semitones between the tune, the notes between and the bass.
        CLEARANCE = 3

        # What it costs the solver to leave a note out: a bass, a note that is new to the
        # chord, and one that is in it already.
        BASS_PRICE = 14
        NEW_PRICE = 9
        DOUBLED_PRICE = 1

        sig do
          params(tune: Line, played: Line, measures: T::Array[Measure], shift: Integer, lowest: Integer)
            .void
        end
        def initialize(tune, played:, measures:, shift:, lowest:)
          @tune = tune
          @played = played
          @measures = measures
          @lowest = lowest
          @ceiling = T.let(BASS_BELOW + [shift, 0].max, Integer)
          @struck = T.let(played.group_by(&:start).sort.to_h, T::Hash[Integer, Line])
        end

        # Rings for a measure at most.
        sig { returns(Line) }
        def bass
          @bass ||= T.let(ringing([*walking, *lonely(walking)].sort_by(&:start)), T.nilable(Line))
        end

        # The most that should stay under each note of the tune, and what each is worth.
        sig { params(most: Integer).returns(T::Array[[Sounding, Integer]]) }
        def inner(most:)
          @struck.flat_map { |tick, notes| between(notes, tick:).first(most) }
        end

        private

        # The lowest note at each moment, unless a lower one still sounds.
        sig { returns(Line) }
        def walking
          @struck.filter_map do |tick, notes|
            low = T.must(notes.min_by(&:pitch))
            next if low.pitch >= @ceiling
            next if @played.any? { |note| note.start < tick && note.at?(tick) && note.pitch < low.pitch }

            pitch = bass_pitch(low.pitch, under: tune_at(tick))
            Sounding.new(start: tick, stop: tick + BAR, pitch:) if pitch
          end
        end

        # A measure with nothing else in it keeps its lowest note.
        sig { params(line: Line).returns(Line) }
        def lonely(line)
          silent = @measures.reject { |measure|
            [*@tune, *line].any? { |note| measure.include?(note.start) }
          }
          silent.filter_map do |measure|
            low = @played.select { |note| measure.include?(note.start) }.min_by(&:pitch)
            Sounding.new(start: low.start, stop: low.stop, pitch: in_range(low.pitch)) if low
          end
        end

        sig { params(line: Line).returns(Line) }
        def ringing(line)
          finish = [*@played, *@tune].map(&:stop).max || 0
          stops = [*line.drop(1).map(&:start), finish]
          line.zip(stops).map { |note, stop| note.until([T.must(stop), finish].min) }
        end

        sig { params(pitch: Integer, under: T.nilable(Sounding)).returns(T.nilable(Integer)) }
        def bass_pitch(pitch, under:)
          pitch = in_range(pitch)
          return pitch unless under

          most = under.pitch - CLEARANCE
          pitch -= OCTAVE while pitch > most && pitch - OCTAVE >= @lowest
          pitch if pitch <= most
        end

        sig { params(pitch: Integer).returns(Integer) }
        def in_range(pitch)
          pitch += OCTAVE while pitch < @lowest
          pitch
        end

        sig { params(tick: Integer).returns(T.nilable(Sounding)) }
        def tune_at(tick) = @tune.reverse_each.find { |note| note.at?(tick) }

        # What fits under the tune at one moment, new names first, and high before low.
        sig { params(notes: Line, tick: Integer).returns(T::Array[[Sounding, Integer]]) }
        def between(notes, tick:)
          top = tune_at(tick)&.pitch
          low = bass.find { |note| note.start == tick }&.pitch
          floor = (low || @lowest) + CLEARANCE
          fitting = notes.filter_map { |note|
            pitch = inner_pitch(note.pitch, top:, floor:)
            Sounding.new(start: tick, stop: note.stop, pitch:) if pitch
          }
          names = [top, low].compact.map { |pitch| pitch % OCTAVE }
          priced(fitting.uniq { |note| note.pitch % OCTAVE }, names:)
        end

        # names are those that the chord has already.
        sig do
          params(notes: Line, names: T::Array[Integer]).returns(T::Array[[Sounding, Integer]])
        end
        def priced(notes, names:)
          doubled, fresh = notes.partition { |note| names.include?(note.pitch % OCTAVE) }
          [
            *fresh.sort_by { |note| -note.pitch }.map { |note| [note, NEW_PRICE] },
            *doubled.sort_by { |note| -note.pitch }.map { |note| [note, DOUBLED_PRICE] }
          ]
        end

        # In the octave that fits between the two, or nil if there is none.
        sig do
          params(pitch: Integer, top: T.nilable(Integer), floor: Integer)
            .returns(T.nilable(Integer))
        end
        def inner_pitch(pitch, top:, floor:)
          most = top ? top - CLEARANCE : HIGHEST_PITCH
          pitch -= OCTAVE while pitch > most
          pitch += OCTAVE while pitch < floor
          pitch if pitch <= most
        end
      end
    end
  end
end
