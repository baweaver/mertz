# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Solo
      # Which octave to play each part of a tune in. It changes as rarely as it can, and where
      # a phrase starts, because a single displaced note breaks a line. Written music has more of its
      # wide leaps there than recordings turned into tabs do.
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

        # The highest note there is, and what one costs that a guitar doesn't have, since it would go.
        LAST_FRET = T.let(Guitar::HIGH_E + Guitar::Hand::MAX_FRET, Integer)
        UNPLAYABLE = 60.0

        # What a semitone out of range costs, and one that is far out.
        TOO_HIGH = 6.0
        TOO_LOW = 4.0
        OUTSIDE = 1.0

        # What it costs a note of the tune if all of its accompaniment came to lie above it. That would have
        # to go, or bury the tune. Without this one high passage pulls everything around it down.
        BURIED = 18.0

        # What it costs that note if all of its accompaniment had to stay where it is, because it can't go
        # any lower. Then the tune comes nearer to it.
        SQUEEZED = 10.0

        # What it costs to change octave where a phrase starts, and elsewhere.
        AT_REST = 30.0
        ANYWHERE = 90.0

        # In ticks: a wait this long takes a note out of its line.
        WAIT = T.let(BAR * 3 / 2, Integer)

        # And where the tune waited for so long, or a figure over it starts or stops.
        ALONE = 10.0

        # How many times that in a run, which goes one way for so many notes.
        IN_A_RUN = 10.0
        RUN = 6

        # How many times that for a tune that nobody sings. Each change breaks its line.
        INSTRUMENT = 3.0

        sig {
          params(
            voices: Division,
            measures: T::Array[Songs::Measure],
            shift: Integer,
            lowest: Integer,
            character: T.nilable(Songs::Character),
            over: T::Set[Strike]
          )
            .void
        }
        def initialize(voices, measures:, shift:, lowest:, character: nil, over: Set.new)
          @over = T.let(over.map(&:first).uniq.sort, T::Array[Integer])
          @sung = T.let(voices.sung, Line)
          @tune = T.let(voices.tune, Line)
          sung = @tune.to_set { |note| [note.start, note.pitch] }
          @under = T.let(voices.played.reject { |note| sung.include?([note.start, note.pitch]) }, Line)
          @room = T.let(character&.room, T.nilable(Integer))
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

        # The cheapest way through the parts.
        sig { returns(T::Array[Change]) }
        def cheapest
          paths = CHOICES.to_h { |octave| [octave, T.let([0.0, [[0, octave]]], Path)] }
          parts.each_with_index do |part, index|
            turn = index.zero? ? 0.0 : turn_at(part.begin)
            paths = CHOICES.to_h { |octave| [octave, extended(paths, to: octave, part:, turn:)] }
          end

          _, found = T.must(paths.values.min_by(&:first))
          # Of two changes in one place the last one counts.
          found.to_h.to_a
        end

        # Measures, cut where a phrase starts in one.
        sig { returns(T::Array[T::Range[Integer]]) }
        def parts
          ends = [*@measures.map(&:start), *breaths, T.must(@measures.last).stop].uniq.sort
          ends.each_cons(2).map { |start, stop| (T.must(start)...T.must(stop)) }
        end

        sig { returns(T::Set[Integer]) }
        def breaths
          @breaths ||= T.let(
            Voices::Breaths
              .new(@tune.map { |note| [note.start, note.stop, note.pitch] }, measures: @measures)
              .starts
              .to_set,
            T.nilable(T::Set[Integer])
          )
        end

        sig do
          params(paths: T::Hash[Integer, Path], to: Integer, part: T::Range[Integer], turn: Float)
            .returns(Path)
        end
        def extended(paths, to:, part:, turn:)
          before, (cost, changes) = T.must(
            paths.min_by { |octave, (cost, _)| cost + turn * (octave - to).abs }
          )
          below = under(part)
          misfit = @tune.select { |note| part.cover?(note.start) }.sum(0.0) { |note|
            pitch = note.pitch + @shift + OCTAVE * to
            next away(pitch, to:) if pedalled?(part)

            misfit(pitch, climax: @climax.cover?(note.start)) + buried(note.pitch, by: OCTAVE * to, below:)
          }
          moved = before == to ? changes : [*changes, [part.begin, to]]
          [cost + turn * (before - to).abs + misfit, moved]
        end

        # Whether something goes on above the tune: a broken chord, or a note that comes between all of its notes. Such
        # a tune needs no room below.
        sig { params(part: T::Range[Integer]).returns(T::Boolean) }
        def pedalled?(part)
          above = @over.bsearch { |tick| tick >= part.begin }
          return true if above && part.cover?(above)

          @pedals ||= T.let(
            Voices::Pedals
              .in([*@tune, *@under].map(&:span))
              .select { |tick, pitch| above?(tick, pitch) }
              .map(&:first)
              .sort,
            T.nilable(T::Array[Integer])
          )
          first = @pedals.bsearch { |tick| tick >= part.begin }
          !first.nil? && part.cover?(first)
        end

        # Whether it is at least as high as the note of the tune before it.
        sig { params(tick: Integer, pitch: Integer).returns(T::Boolean) }
        def above?(tick, pitch)
          @at ||= T.let(@tune.map(&:start), T.nilable(T::Array[Integer]))
          after = @at.bsearch_index { |start| start > tick } || @at.size
          after.positive? && T.must(@tune[after - 1]).pitch <= pitch
        end

        # What it costs that kind of tune to leave the octave that it was written in, or the guitar.
        sig { params(pitch: Integer, to: Integer).returns(Float) }
        def away(pitch, to:)
          return UNPLAYABLE unless pitch.between?(@lowest, LAST_FRET)

          UP_THE_NECK * OCTAVE * to.abs + TOO_LOW * [@lowest - pitch, 0].max + TOO_HIGH * [pitch - HIGH_TOP, 0].max
        end

        # The pitches of what accompanies a part, as they are written.
        sig { params(part: T::Range[Integer]).returns(T::Array[Integer]) }
        def under(part)
          @below ||= T.let({}, T.nilable(T::Hash[T::Range[Integer], T::Array[Integer]]))
          @below[part] ||= @under.select { |note| part.cover?(note.start) }.map(&:pitch)
        end

        # What it costs that notes which were under the tune would be over it.
        sig { params(pitch: Integer, by: Integer, below: T::Array[Integer]).returns(Float) }
        def buried(pitch, by:, below:)
          return 0.0 if by >= 0 || below.empty? || @room.nil?

          # It moves with the tune, unless that is below the guitar. Then it has to stay.
          left = below.select { |other| other + @shift + by < @lowest }
          over = left.count { |other| other < pitch && other >= pitch + by }
          (BURIED * over + SQUEEZED * (left.size - over)) / below.size
        end

        # The first note from there on starts a phrase, or it doesn't.
        sig { params(tick: Integer).returns(Float) }
        def turn_at(tick)
          note = @tune.find { |one| one.start >= tick }
          return ALONE if note && (alone?(note) || new_texture?(tick))

          price = note.nil? || breaths.include?(note.start) ? AT_REST : ANYWHERE
          price *= IN_A_RUN if running?(tick)
          @room ? INSTRUMENT * price : price
        end

        sig { params(from: Integer, to: Integer).returns(T::Boolean) }
        def over_in?(from, to)
          first = @over.bsearch { |at| at >= from }
          !first.nil? && first < to
        end

        # Whether a broken chord over the tune starts there, or has just stopped.
        sig { params(tick: Integer).returns(T::Boolean) }
        def new_texture?(tick)
          before, after = [tick - BAR, tick].map { |from| over_in?(from, from + BAR) }
          before != after
        end

        # Whether it stands by itself, with a long wait before it or after it.
        sig { params(note: Sounding).returns(T::Boolean) }
        def alone?(note)
          index = T.must(@tune.index(note))
          before, after = (@tune[index - 1] if index.positive?), @tune[index + 1]
          [before, after].any? { |other| other.nil? || (other.start - note.start).abs >= WAIT }
        end

        # Whether the tune runs up or down there without turning back.
        sig { params(tick: Integer).returns(T::Boolean) }
        def running?(tick)
          at = @tune.index { |note| note.start >= tick } || @tune.size
          around = @tune[[at - RUN / 2, 0].max, RUN].to_a.map(&:pitch)
          moves = Common::Neighbors.in(around).map { |one, other| other <=> one }
          around.size == RUN && moves.uniq.one? && !moves.first.to_i.zero?
        end

        sig { params(pitch: Integer, climax: T::Boolean).returns(Float) }
        def misfit(pitch, climax:)
          over = pitch - EASY_TOP
          under = @lowest + room_below(climax:) - pitch
          return UNPLAYABLE unless pitch.between?(@lowest, LAST_FRET)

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
