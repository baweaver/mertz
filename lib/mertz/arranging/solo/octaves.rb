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

        # A tune that is written high is bright, and should stay so. The tunes of 37 piano pieces lay at this pitch on
        # average, and of each semitone above it the people who arranged them for guitar kept so much.
        USUAL_HEIGHT = 69
        STAYS_BRIGHT = 0.3

        # With fewer there is no room for a bass at all.
        LEAST_ROOM = 6

        # The least that a voice needs, which can't move about.
        VOICE_ROOM = 3

        # Hardly any voice has a part that spans more. An instrument's tune may, and in one octave
        # its few highest notes would pull all of it down.
        VOICE = 24

        # The highest note there is, and what one costs that a guitar doesn't have, since it would go.
        LAST_FRET = T.let(Guitar::HIGH_E + Guitar::Hand::MAX_FRET, Integer)
        UNPLAYABLE = 180.0

        # In ticks: a note counts for as long as it lasts, up to this. Counted one by one, the many notes of a fast
        # measure outvote what it costs to break the line there.
        COUNTED = BEAT

        # What a semitone out of range costs, and one that is far out.
        TOO_HIGH = 12.0
        TOO_LOW = 4.0
        OUTSIDE = 1.0

        # The same for one that is a little too low. A tune that came down for one high passage goes up again after it.
        SUNK = 3.0

        # What it costs a note of the tune if all of its accompaniment came to lie above it. That would have
        # to go, or bury the tune. Without this one high passage pulls everything around it down.
        BURIED = 6.0

        # What it costs that note if all of its accompaniment had to stay where it is, because it can't go
        # any lower. Then the tune comes nearer to it.
        SQUEEZED = 3.0

        # What it costs to change octave where a phrase starts, and elsewhere. A phrase that goes on from the last one
        # by a step or on the same note, with a short rest at most, is elsewhere: there everybody hears it. In
        # 80 pieces that were reviewed 51 changes tore such a step apart, and 4 do now.
        AT_REST = 90.0
        ANYWHERE = 270.0

        # How many times that where a phrase would then lie lower than the one before it, though it was written higher,
        # or the other way around. A climax must not sink.
        TURNED = 2.0

        # What it costs a quarter note to lie in another octave than most of the measures with the same tune. In those
        # pieces 4 of 100 such measures did, and 1 does now.
        AGAIN = 16.0

        # How often it looks again after it knows where those lie. After that hardly anything changes.
        ROUNDS = 2

        # With fewer notes a measure isn't the same as another, but only as empty.
        FEWEST = 2

        # In semitones, and in ticks: a step is heard as one line through a rest of half a beat. In 129 pieces that changes
        # octave somewhere else because of it, 80 such steps are torn apart, where it was 341.
        STEP = 2
        REST = T.let(BEAT / 2, Integer)

        # In ticks: a wait this long takes a note out of its line.
        WAIT = T.let(BAR * 3 / 2, Integer)

        # And where the tune waited for so long, or a figure over it starts or stops.
        ALONE = 10.0

        # How many times that in a run, which goes one way for so many notes.
        IN_A_RUN = 10.0
        RUN = 6

        # The mean pitch of a line, where a note counts for as long as it lasts.
        T::Sig::WithoutRuntime.sig { params(line: Line).returns(Float) }
        def self.height_of(line)
          return 0.0 if line.empty?

          line.sum { |note| note.pitch * note.length }.fdiv(line.sum(&:length))
        end

        # How many semitones higher than usual a tune should lie, from how high it was written.
        T::Sig::WithoutRuntime.sig { params(line: Line).returns(Float) }
        def self.lift(line) = STAYS_BRIGHT * [height_of(line) - USUAL_HEIGHT, 0].max

        T::Sig::WithoutRuntime.sig {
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
          @room = T.let(character&.room&.then { |room| room + Octaves.lift(@tune).round }, T.nilable(Integer))
          @climax = T.let(character&.climax || (0...0), T::Range[Integer])
          @measures = measures
          @shift = shift
          @lowest = lowest
          @usual = T.let({}, T::Hash[Integer, Integer])
        end

        T::Sig::WithoutRuntime.sig { returns(T::Array[Change]) }
        def changes
          return settled if @room || @sung.empty? || wider_than_a_voice?

          octave = octave_for(@tune)
          low = T.must(@tune.map(&:pitch).min) + @shift + OCTAVE * octave
          low < @lowest + VOICE_ROOM ? around_voice : [[0, octave]]
        end

        private

        T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
        def wider_than_a_voice?
          low, high = @sung.map(&:pitch).minmax
          T.must(high) - T.must(low) > VOICE
        end

        # The cheapest way, and then again with what comes back in the octave that most of it is in.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Change]) }
        def settled
          ROUNDS.times.reduce(cheapest) do |found, _|
            @usual = usual_in(found)
            cheapest
          end
        end

        # For each note of a measure that comes back, the octave that it mostly has. Of two that are as common the
        # first one counts.
        T::Sig::WithoutRuntime.sig { params(found: T::Array[Change]).returns(T::Hash[Integer, Integer]) }
        def usual_in(found)
          returning.each_with_object({}) do |ticks, usual|
            octaves = ticks.map { |tick| T.must(found.reverse_each.find { |start, _| start <= tick }).last }
            most = T.must(octaves.uniq.max_by { |octave| [octaves.count(octave), -T.must(octaves.index(octave))] })
            ticks.each { |tick| usual[tick] = most }
          end
        end

        # Notes that are the same one in measures with the same tune, as the ticks where they start.
        T::Sig::WithoutRuntime.sig { returns(T::Array[T::Array[Integer]]) }
        def returning
          @returning ||= T.let(
            begin
              tunes = @measures.group_by { |measure|
                tune_in(measure.start...measure.stop).map { |note| [note.start - measure.start, note.pitch] }
              }
              tunes = tunes.select { |tune, measures| tune.size >= FEWEST && measures.size > 1 }
              tunes.flat_map { |tune, measures|
                tune.map { |into, _| measures.map { |measure| measure.start + into } }
              }
            end,
            T.nilable(T::Array[T::Array[Integer]])
          )
        end

        T::Sig::WithoutRuntime.sig { params(part: T::Range[Integer]).returns(Line) }
        def tune_in(part)
          @tune_in ||= T.let({}, T.nilable(T::Hash[T::Range[Integer], Line]))
          @tune_in[part] ||= @tune.select { |note| part.cover?(note.start) }
        end

        # The cheapest way through the parts.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Change]) }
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
        T::Sig::WithoutRuntime.sig { returns(T::Array[T::Range[Integer]]) }
        def parts
          ends = [*@measures.map(&:start), *breaths, T.must(@measures.last).stop].uniq.sort
          ends.each_cons(2).map { |start, stop| (T.must(start)...T.must(stop)) }
        end

        T::Sig::WithoutRuntime.sig { returns(T::Set[Integer]) }
        def breaths
          @breaths ||= T.let(
            Voices::Breaths
              .new(@tune.map { |note| [note.start, note.stop, note.pitch] }, measures: @measures)
              .starts
              .to_set,
            T.nilable(T::Set[Integer])
          )
        end

        T::Sig::WithoutRuntime.sig do
          params(paths: T::Hash[Integer, Path], to: Integer, part: T::Range[Integer], turn: Float)
            .returns(Path)
        end
        def extended(paths, to:, part:, turn:)
          toll = -> (from) {
            from == to ? 0.0 : turn * (from - to).abs * (turned?(part.begin, by: to - from) ? TURNED : 1.0)
          }
          before, (cost, changes) = T.must(paths.min_by { |octave, (cost, _)| cost + toll.call(octave) })
          moved = before == to ? changes : [*changes, [part.begin, to]]
          [cost + toll.call(before) + tune_in(part).sum(0.0) { |note| cost_of(note, to:, part:) }, moved]
        end

        # What it costs a note of the tune to lie in an octave.
        T::Sig::WithoutRuntime.sig { params(note: Sounding, to: Integer, part: T::Range[Integer]).returns(Float) }
        def cost_of(note, to:, part:)
          pitch = note.pitch + @shift + OCTAVE * to
          return UNPLAYABLE unless pitch.between?(@lowest, LAST_FRET)

          again = @usual.fetch(note.start, to) == to ? 0.0 : AGAIN
          place = if pedalled?(part)
            away(pitch, to:)
          else
            misfit(pitch, climax: @climax.cover?(note.start)) + buried(note.pitch, by: OCTAVE * to, below: under(part))
          end

          (again + place) * [note.length, COUNTED].min / COUNTED
        end

        # Whether the phrases before and after a tick would change which of them is higher.
        T::Sig::WithoutRuntime.sig { params(tick: Integer, by: Integer).returns(T::Boolean) }
        def turned?(tick, by:)
          before, after = tops_around(tick)
          return false if before.nil? || after.nil?

          (after - before) * (after - before + OCTAVE * by) < 0
        end

        # The highest notes of the phrase that ends at a tick, and of the one that goes on there or after a rest.
        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(T::Array[T.nilable(Integer)]) }
        def tops_around(tick)
          @tops ||= T.let({}, T.nilable(T::Hash[Integer, T::Array[T.nilable(Integer)]]))
          @tops[tick] ||= begin
            first = @tune.map(&:start).find { |start| start >= tick } || tick
            ends = [0, *breaths.sort, T.must(@measures.last).stop]
            before, after = ends.reverse.find { |at| at < tick }, ends.find { |at| at > first }
            [before.to_i...tick, tick...after].map { |part| tune_in(part).map(&:pitch).max }
          end
        end

        # Whether something goes on above the tune: a broken chord, or a note that comes between all of its notes. Such
        # a tune needs no room below.
        T::Sig::WithoutRuntime.sig { params(part: T::Range[Integer]).returns(T::Boolean) }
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
        T::Sig::WithoutRuntime.sig { params(tick: Integer, pitch: Integer).returns(T::Boolean) }
        def above?(tick, pitch)
          @at ||= T.let(@tune.map(&:start), T.nilable(T::Array[Integer]))
          after = @at.bsearch_index { |start| start > tick } || @at.size
          after.positive? && T.must(@tune[after - 1]).pitch <= pitch
        end

        # What it costs that kind of tune to leave the octave that it was written in.
        T::Sig::WithoutRuntime.sig { params(pitch: Integer, to: Integer).returns(Float) }
        def away(pitch, to:)
          UP_THE_NECK * OCTAVE * to.abs + TOO_HIGH * [pitch - HIGH_TOP, 0].max
        end

        # The pitches of what accompanies a part, as they are written.
        T::Sig::WithoutRuntime.sig { params(part: T::Range[Integer]).returns(T::Array[Integer]) }
        def under(part)
          @below ||= T.let({}, T.nilable(T::Hash[T::Range[Integer], T::Array[Integer]]))
          @below[part] ||= @under.select { |note| part.cover?(note.start) }.map(&:pitch)
        end

        # What it costs that notes which were under the tune would be over it.
        T::Sig::WithoutRuntime.sig { params(pitch: Integer, by: Integer, below: T::Array[Integer]).returns(Float) }
        def buried(pitch, by:, below:)
          return 0.0 if by >= 0 || below.empty?

          # It moves with the tune, unless that is below the guitar. Then it has to stay.
          left = below.select { |other| other + @shift + by < @lowest }
          over = left.count { |other| other < pitch && other >= pitch + by }
          (BURIED * over + SQUEEZED * (left.size - over)) / below.size
        end

        # The first note from there on starts a phrase, or it doesn't.
        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(Float) }
        def turn_at(tick)
          note = @tune.find { |one| one.start >= tick }
          return ALONE if note && (alone?(note) || new_texture?(tick))

          price = note.nil? || far?(note) || (breaths.include?(note.start) && !joined?(note)) ? AT_REST : ANYWHERE
          running?(tick) ? IN_A_RUN * price : price
        end

        T::Sig::WithoutRuntime.sig { params(from: Integer, to: Integer).returns(T::Boolean) }
        def over_in?(from, to)
          first = @over.bsearch { |at| at >= from }
          !first.nil? && first < to
        end

        # Whether a measure begins there with a broken chord over the tune, and the one before had none, or the other way
        # around. Within a measure the tune goes on.
        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(T::Boolean) }
        def new_texture?(tick)
          return false unless Songs::Measure.at(@measures, tick:).start == tick

          before, after = [tick - BAR, tick].map { |from| over_in?(from, from + BAR) }
          before != after
        end

        # Whether it stands by itself, with a long wait before it or after it.
        T::Sig::WithoutRuntime.sig { params(note: Sounding).returns(T::Boolean) }
        def alone?(note)
          index = T.must(@tune.index(note))
          before, after = (@tune[index - 1] if index.positive?), @tune[index + 1]
          [before, after].any? { |other| other.nil? || (other.start - note.start).abs >= WAIT }
        end

        # Whether it lies in another register than the note before it, as an answer to a low bell does. No line is torn
        # there, since there was none.
        T::Sig::WithoutRuntime.sig { params(note: Sounding).returns(T::Boolean) }
        def far?(note)
          index = T.must(@tune.index(note))
          before = @tune[index - 1] if index.positive?
          !before.nil? && (note.pitch - before.pitch).abs > OCTAVE
        end

        # Whether it goes on from the note before it by a step, or repeats it, with a short rest between them at most.
        T::Sig::WithoutRuntime.sig { params(note: Sounding).returns(T::Boolean) }
        def joined?(note)
          index = T.must(@tune.index(note))
          before = @tune[index - 1] if index.positive?
          !before.nil? && (note.pitch - before.pitch).abs <= STEP && note.start - before.stop <= REST
        end

        # Whether the tune runs up or down there without turning back.
        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(T::Boolean) }
        def running?(tick)
          at = @tune.index { |note| note.start >= tick } || @tune.size
          around = @tune[[at - RUN / 2, 0].max, RUN].to_a.map(&:pitch)
          moves = Common::Neighbors.in(around).map { |one, other| other <=> one }
          around.size == RUN && moves.uniq.one? && !moves.first.to_i.zero?
        end

        T::Sig::WithoutRuntime.sig { params(pitch: Integer, climax: T::Boolean).returns(Float) }
        def misfit(pitch, climax:)
          over = pitch - EASY_TOP
          under = @lowest + room_below(climax:) - pitch
          return over * (pitch > HIGH_TOP ? TOO_HIGH : OUTSIDE) + effort(EASY_TOP, climax:) if over.positive?
          return under * (pitch < @lowest + LEAST_ROOM ? TOO_LOW : SUNK) if under.positive?

          effort(pitch, climax:)
        end

        T::Sig::WithoutRuntime.sig { params(climax: T::Boolean).returns(Integer) }
        def room_below(climax:)
          room = @room or return ROOM_BELOW

          room + (climax ? CLIMAX_ROOM : 0)
        end

        # What going up the neck costs, for a tune that has the choice.
        T::Sig::WithoutRuntime.sig { params(pitch: Integer, climax: T::Boolean).returns(Float) }
        def effort(pitch, climax:)
          @room && !climax ? UP_THE_NECK * [pitch - SEVENTH_FRET, 0].max : 0.0
        end

        # The voice stays in one octave. An interlude that is too high for a guitar comes down
        # by itself.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Change]) }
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

        T::Sig::WithoutRuntime.sig { params(group: Line, octave: Integer).returns(Integer) }
        def octaves_over(group, octave:)
          top = T.must(group.map(&:pitch).max) + @shift + OCTAVE * octave
          [(top - HIGH_TOP).fdiv(OCTAVE).ceil, 0].max
        end

        # As low as there is room for.
        T::Sig::WithoutRuntime.sig { returns(Integer) }
        def voice_octave
          highest = octave_for(@sung)
          low = T.must(@sung.map(&:pitch).min) + @shift + OCTAVE * (highest - 1)
          low >= @lowest + VOICE_ROOM ? highest - 1 : highest
        end

        # The highest that stays in range.
        T::Sig::WithoutRuntime.sig { params(line: Line).returns(Integer) }
        def octave_for(line)
          top = T.must(line.map(&:pitch).max) + @shift
          down = -[(top - HIGH_TOP).fdiv(OCTAVE).ceil, 0].max
          top + OCTAVE * (down + 1) <= EASY_TOP ? down + 1 : down
        end
      end
    end
  end
end
