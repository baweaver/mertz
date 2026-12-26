# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Solo
      # Which octave to play each part of a tune in. It changes as rarely as it can, and where
      # the tune breathes, because a single displaced note breaks a line.
      class Octaves
        extend T::Sig

        # The tick where it starts, and how many octaves up.
        Change = T.type_alias { [Integer, Integer] }

        # A path is what it costs, and its changes.
        Path = T.type_alias { [Float, T::Array[Change]] }

        CHOICES = T.let((-3..1).to_a.freeze, T::Array[Integer])

        # Fret 12 on the first string if it can be helped, and fret 15 if not.
        EASY_TOP = 76
        HIGH_TOP = 79

        # Semitones that a tune wants above the lowest string.
        ROOM_BELOW = 14

        # A tune that nobody sings lies where it suits the character of the piece. It goes past the
        # seventh fret for the climax, and otherwise each semitone there costs this much.
        SEVENTH_FRET = 71
        UP_THE_NECK = 0.8
        CLIMAX_ROOM = 6

        # With fewer there is no room for a bass at all.
        LEAST_ROOM = 6

        # The least that a voice needs, which can't move about.
        VOICE_ROOM = 3

        # Hardly any voice has a part that spans more. An instrument's tune may, and in one octave
        # its few highest notes would pull all of it down.
        VOICE = 24

        # What a semitone out of range costs, and one that is far out.
        TOO_HIGH = 6.0
        TOO_LOW = 4.0
        OUTSIDE = 1.0

        # What it costs to change octave where the tune rests or holds a note, and elsewhere.
        AT_REST = 30.0
        ANYWHERE = 90.0

        sig {
          params(
            voices: Voices,
            measures: T::Array[Measure],
            shift: Integer,
            lowest: Integer,
            character: T.nilable(Character)
          )
            .void
        }
        def initialize(voices, measures:, shift:, lowest:, character: nil)
          @sung = T.let(voices.sung, Line)
          @tune = T.let(voices.tune, Line)
          @room = T.let(character&.manner&.room, T.nilable(Integer))
          @climax = T.let(character&.climax || (0...0), T::Range[Integer])
          @measures = measures
          @shift = shift
          @lowest = lowest
        end

        sig { returns(T::Array[Change]) }
        def changes
          return cheapest if @room || @sung.empty? || wider_than_a_voice?

          octave = octave_for(@tune)
          low = T.must(@tune.map(&:pitch).min) + @shift + OCTAVE * octave
          low < @lowest + VOICE_ROOM ? around_voice : [[0, octave]]
        end

        private

        sig { returns(T::Boolean) }
        def wider_than_a_voice?
          low, high = @sung.map(&:pitch).minmax
          T.must(high) - T.must(low) > VOICE
        end

        # The cheapest way through the measures.
        sig { returns(T::Array[Change]) }
        def cheapest
          paths = CHOICES.to_h { |octave| [octave, T.let([0.0, [[0, octave]]], Path)] }
          @measures.each_with_index do |measure, index|
            turn = index.zero? ? 0.0 : turn_at(measure)
            paths = CHOICES.to_h { |octave| [octave, extended(paths, to: octave, measure:, turn:)] }
          end

          _, found = T.must(paths.values.min_by(&:first))
          # Of two changes in one place the last one counts.
          found.to_h.to_a
        end

        sig do
          params(paths: T::Hash[Integer, Path], to: Integer, measure: Measure, turn: Float)
            .returns(Path)
        end
        def extended(paths, to:, measure:, turn:)
          before, (cost, changes) = T.must(
            paths.min_by { |octave, (cost, _)| cost + turn * (octave - to).abs }
          )
          inside = @tune.select { |note| measure.include?(note.start) }
          misfit = inside.sum(0.0) { |note|
            misfit(note.pitch + @shift + OCTAVE * to, climax: @climax.cover?(note.start))
          }
          moved = before == to ? changes : [*changes, [measure.start, to]]
          [cost + turn * (before - to).abs + misfit, moved]
        end

        sig { params(measure: Measure).returns(Float) }
        def turn_at(measure)
          before = @tune.reverse_each.find { |note| note.start < measure.start }
          rests = before.nil? || before.stop < measure.start || before.length >= BEAT
          rests ? AT_REST : ANYWHERE
        end

        sig { params(pitch: Integer, climax: T::Boolean).returns(Float) }
        def misfit(pitch, climax:)
          over = pitch - EASY_TOP
          under = @lowest + room_below(climax:) - pitch
          return over * (pitch > HIGH_TOP ? TOO_HIGH : OUTSIDE) + effort(EASY_TOP, climax:) if over.positive?
          return under * (pitch < @lowest + LEAST_ROOM ? TOO_LOW : OUTSIDE) if under.positive?

          effort(pitch, climax:)
        end

        sig { params(climax: T::Boolean).returns(Integer) }
        def room_below(climax:)
          room = @room or return ROOM_BELOW

          room + (climax ? CLIMAX_ROOM : 0)
        end

        # What going up the neck costs, for a tune that has the choice.
        sig { params(pitch: Integer, climax: T::Boolean).returns(Float) }
        def effort(pitch, climax:)
          @room && !climax ? UP_THE_NECK * [pitch - SEVENTH_FRET, 0].max : 0.0
        end

        # The voice stays in one octave. An interlude that is too high for a guitar comes down
        # by itself.
        sig { returns(T::Array[Change]) }
        def around_voice
          starts = @sung.to_set(&:start)
          octave = voice_octave
          groups = @tune.chunk_while { |one, other|
            starts.include?(one.start) == starts.include?(other.start)
          }
          changes = groups.map { |group|
            first = T.must(group.first)
            sung = starts.include?(first.start)
            [first.start, sung ? octave : octave - octaves_over(group, octave:)]
          }
          [[0, T.must(changes.first).last], *changes.drop(1)]
            .chunk_while { |one, other| one.last == other.last }
            .map { |same| T.must(same.first) }
        end

        sig { params(group: Line, octave: Integer).returns(Integer) }
        def octaves_over(group, octave:)
          top = T.must(group.map(&:pitch).max) + @shift + OCTAVE * octave
          [(top - HIGH_TOP).fdiv(OCTAVE).ceil, 0].max
        end

        # As low as there is room for.
        sig { returns(Integer) }
        def voice_octave
          highest = octave_for(@sung)
          low = T.must(@sung.map(&:pitch).min) + @shift + OCTAVE * (highest - 1)
          low >= @lowest + VOICE_ROOM ? highest - 1 : highest
        end

        # The highest that stays in range.
        sig { params(line: Line).returns(Integer) }
        def octave_for(line)
          top = T.must(line.map(&:pitch).max) + @shift
          down = -[(top - HIGH_TOP).fdiv(OCTAVE).ceil, 0].max
          top + OCTAVE * (down + 1) <= EASY_TOP ? down + 1 : down
        end
      end
    end
  end
end
