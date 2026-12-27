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

        # G3. From here on up, two notes next to each other are a color and not a blur.
        CLEAR = 55

        # What it costs a bass line to change octave, and to lie a semitone above the lowest
        # string.
        LEAP = 24.0
        HEIGHT = 0.25

        # What it costs that no hand reaches it under the tune. It would be left out, though an octave higher it
        # can nearly always be played.
        OUT_OF_REACH = 20.0

        # What it costs the solver to leave a note out: a pedal that comes between the notes of the tune, a bass, a
        # note of an inner voice, one that is new to the chord, one that drones, and one that is in it already.
        PEDAL_PRICE = 16
        BASS_PRICE = 14
        LINE_PRICE = 12
        NEW_PRICE = 9
        DRONE_PRICE = 4
        DOUBLED_PRICE = 1

        # The same for an inner note in a duet, where the other guitar fills in too.
        DUET_PRICE = 4

        sig do
          params(
            tune: Line,
            played: Line,
            measures: T::Array[Songs::Measure],
            shift: Integer,
            lowest: Integer,
            reach: Reach,
            lines: T::Array[T::Array[Span]]
          )
            .void
        end
        def initialize(tune, played:, measures:, shift:, lowest:, reach:, lines: [])
          @reach = reach
          @lines = lines
          @tune = tune
          @played = played
          @measures = measures
          @lowest = lowest
          @ceiling = T.let(BASS_BELOW + [shift, 0].max, Integer)
          sung = tune.to_set { |note| [note.start, note.pitch] }
          under = played.map(&:span).reject { |start, _, pitch| sung.include?([start, pitch]) }
          @drones = T.let(Voices::Drones.in(under), T::Set[Strike])
          @pedals = T.let(pedals_in(played, sung:), T::Hash[Integer, Sounding])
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
          @struck.flat_map do |tick, notes|
            pedal = @pedals[tick]
            pedal ? [[pedal, PEDAL_PRICE]] : between(notes, tick:).first(most)
          end
        end

        # Each note that accompanies => which voice it is in. After a rest a voice is another one, since it may
        # come back or not.
        sig { returns(T::Hash[Strike, Integer]) }
        def voices = @voices ||= T.let(numbered, T.nilable(T::Hash[Strike, Integer]))

        private

        sig { returns(T::Hash[Strike, Integer]) }
        def numbered
          phrases = placed.flat_map { |line|
            line.slice_when { |(one, _), (other, _)| other.first - one[1] > Registers::REST }.to_a
          }
          phrases.each_with_index.with_object({}) do |(phrase, voice), found|
            phrase.each { |(start, _, _), place| found[[start, place]] ||= voice if place }
          end
        end

        # They stay where they were written, though they may be above the tune.
        sig { params(played: Line, sung: T::Set[Strike]).returns(T::Hash[Integer, Sounding]) }
        def pedals_in(played, sung:)
          found = Voices::Pedals.in([*@tune, *played].map(&:span)) - sung
          played.select { |note| found.include?([note.start, note.pitch]) }.to_h { |note| [note.start, note] }
        end

        # The lowest note at each moment, unless a lower one still sounds.
        sig { returns(Line) }
        def walking
          @walking ||= T.let(in_one_line(lowest_notes), T.nilable(Line))
        end

        sig { returns(Line) }
        def lowest_notes
          @struck.filter_map do |tick, notes|
            next if @pedals.key?(tick)

            low = T.must(notes.min_by(&:pitch))
            next if low.pitch >= @ceiling || sung_at(tick).include?(low.pitch)
            next if @played.any? { |note| note.start < tick && note.at?(tick) && note.pitch < low.pitch }

            low
          end
        end

        # What the tune strikes at a moment. The same note can't be its own accompaniment.
        sig { params(tick: Integer).returns(T::Array[Integer]) }
        def sung_at(tick) = @tune.select { |note| note.start == tick }.map(&:pitch)

        # The octave for each note that keeps the shape of the line, changing only where a note
        # would be out of reach or run into the tune. Where everything plays the same note in octaves, the
        # higher ones keep the shape, and the bass is as low as it goes.
        sig { params(line: Line).returns(Line) }
        def in_one_line(line)
          paths = T.let({0 => [0.0, []]}, T::Hash[Integer, [Float, Line]])
          line.each do |note|
            choices = octaves_for(note)
            next if choices.empty?

            choices = choices.min(1) if bare?(note)
            paths = choices.to_h { |octave| [octave, onward(paths, to: octave, note:)] }
          end

          T.must(paths.values.min_by(&:first)).last
        end

        sig do
          params(paths: T::Hash[Integer, [Float, Line]], to: Integer, note: Sounding)
            .returns([Float, Line])
        end
        def onward(paths, to:, note:)
          step = -> (octave, line) { line.empty? ? 0.0 : LEAP * (octave - to).abs }
          before, (cost, line) = T.must(
            paths.min_by { |octave, (total, found)| total + step.call(octave, found) }
          )
          pitch = note.pitch + OCTAVE * to
          placed = Sounding.new(start: note.start, stop: note.start + BAR, pitch:)
          far = reached?(pitch, tick: note.start) ? 0.0 : OUT_OF_REACH
          [cost + step.call(before, line) + HEIGHT * (pitch - @lowest) + far, [*line, placed]]
        end

        # Whether a hand that holds the tune can get to it.
        sig { params(pitch: Integer, tick: Integer).returns(T::Boolean) }
        def reached?(pitch, tick:)
          top = tune_at(tick)
          top.nil? || @reach.both?(pitch, top.pitch)
        end

        # Whether it is in a passage where nothing but the same note is struck in other octaves. A single
        # moment like that is chance.
        sig { params(note: Sounding).returns(T::Boolean) }
        def bare?(note)
          @bare ||= T.let(
            begin
              passages = @struck.keys.sort.chunk_while { |one, other| octaves?(one) == octaves?(other) }
              passages.select { |ticks| ticks.size > 1 && octaves?(T.must(ticks.first)) }.flatten.to_set
            end,
            T.nilable(T::Set[Integer])
          )
          @bare.include?(note.start)
        end

        sig { params(tick: Integer).returns(T::Boolean) }
        def octaves?(tick)
          together = [*@struck.fetch(tick), tune_at(tick)].compact.map(&:pitch)
          together.uniq.size > 1 && together.uniq { |pitch| pitch % OCTAVE }.one?
        end

        # How many octaves up it can go.
        sig { params(note: Sounding).returns(T::Array[Integer]) }
        def octaves_for(note)
          under = tune_at(note.start)
          most = under ? under.pitch - CLEARANCE : @ceiling + OCTAVE
          (-2..2).select { |octave| (note.pitch + OCTAVE * octave).between?(@lowest, most) }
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
          low, floor = bass_at(tick)&.pitch, floor_at(tick)
          voices = courses.fetch(tick, {})
          fitting = left_over(notes, tick:, low:).filter_map { |note|
            pitch = voices.fetch(note.pitch % OCTAVE) { inner_pitch(note.pitch, top:, floor:) }
            Sounding.new(start: tick, stop: note.stop, pitch:) if pitch
          }
          names = [top, low].compact.map { |pitch| pitch % OCTAVE }
          priced(
            fitting.uniq { |note| note.pitch % OCTAVE },
            names:,
            line: voices.keys,
            drones: drones_at(tick, notes:)
          )
        end

        # The notes that are neither the tune nor the bass, which would only double themselves.
        sig { params(notes: Line, tick: Integer, low: T.nilable(Integer)).returns(Line) }
        def left_over(notes, tick:, low:)
          under = notes.map(&:pitch).min if low
          notes.reject { |note| sung_at(tick).include?(note.pitch) || note.pitch == under }
        end

        # The names of the notes that drone there.
        sig { params(tick: Integer, notes: Line).returns(T::Array[Integer]) }
        def drones_at(tick, notes:)
          notes.map(&:pitch).select { |pitch| @drones.include?([tick, pitch]) }.map { |pitch| pitch % OCTAVE }
        end

        # names are those that the chord has already, line those of the inner voices, and drones those that
        # come back over and over. The dearest come first, and of those the highest.
        sig do
          params(notes: Line, names: T::Array[Integer], line: T::Array[Integer], drones: T::Array[Integer])
            .returns(T::Array[[Sounding, Integer]])
        end
        def priced(notes, names:, line:, drones:)
          kinds = {DRONE_PRICE => drones, LINE_PRICE => line, DOUBLED_PRICE => names}
          found = notes.map { |note|
            price, = kinds.find { |_, list| list.include?(note.pitch % OCTAVE) }
            [note, price || NEW_PRICE]
          }
          found.sort_by { |note, price| [-price, -note.pitch] }
        end

        # A dissonance stays where it was written if it is high enough to be clear.
        sig { params(pitch: Integer, top: T.nilable(Integer), floor: Integer).returns(T::Boolean) }
        def close?(pitch, top:, floor:)
          pitch >= CLEAR && pitch < (top || Theory::Semitones::HIGHEST_PITCH) && pitch > floor - CLEARANCE
        end

        # Name of a note of a voice, by where it starts => its pitch in the octave of that voice, or nil if it has no
        # room there. The first line has the first say.
        sig { returns(T::Hash[Integer, T::Hash[Integer, T.nilable(Integer)]]) }
        def courses
          @courses ||= T.let(
            placed.each_with_object({}) { |line, found|
              line.each { |(start, _, pitch), place| (found[start] ||= {})[pitch % OCTAVE] ||= place }
            },
            T.nilable(T::Hash[Integer, T::Hash[Integer, T.nilable(Integer)]])
          )
        end

        # The notes of each line, with the pitch that they get.
        sig { returns(T::Array[T::Array[[Span, T.nilable(Integer)]]]) }
        def placed
          @placed ||= T.let(
            @lines.each_with_index.map { |line, index|
              low = index == @lines.size - 1
              registers = Registers.new { |tick, pitch| low ? low?(tick, pitch) : room?(tick, pitch) }
              line.zip(registers.call(line))
            },
            T.nilable(T::Array[T::Array[[Span, T.nilable(Integer)]]])
          )
        end

        # Whether the lowest line may lie there. Where it is the bass, only the bass will do.
        sig { params(tick: Integer, pitch: Integer).returns(T::Boolean) }
        def low?(tick, pitch)
          under = bass_at(tick)&.pitch
          under && ((under - pitch) % OCTAVE).zero? ? under == pitch : room?(tick, pitch)
        end

        # Whether an inner voice may lie there.
        sig { params(tick: Integer, pitch: Integer).returns(T::Boolean) }
        def room?(tick, pitch)
          top = tune_at(tick)&.pitch
          floor = floor_at(tick)
          close?(pitch, top:, floor:) || pitch.between?(floor, top ? top - CLEARANCE : Theory::Semitones::HIGHEST_PITCH)
        end

        sig { params(tick: Integer).returns(Integer) }
        def floor_at(tick) = (bass_at(tick)&.pitch || @lowest) + CLEARANCE

        sig { params(tick: Integer).returns(T.nilable(Sounding)) }
        def bass_at(tick)
          @basses ||= T.let(bass.to_h { |note| [note.start, note] }, T.nilable(T::Hash[Integer, Sounding]))
          @basses[tick]
        end

        # In the octave that fits between the two, or nil if there is none.
        sig do
          params(pitch: Integer, top: T.nilable(Integer), floor: Integer)
            .returns(T.nilable(Integer))
        end
        def inner_pitch(pitch, top:, floor:)
          return pitch if close?(pitch, top:, floor:)

          most = top ? top - CLEARANCE : Theory::Semitones::HIGHEST_PITCH
          pitch -= OCTAVE while pitch > most
          pitch += OCTAVE while pitch < floor
          pitch if pitch <= most
        end
      end
    end
  end
end
