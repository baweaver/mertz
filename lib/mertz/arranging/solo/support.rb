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

        # The same over a bass below D3, where a third turns to mud.
        CLEARANCE_LOW = 5
        LOW_BASS = 50

        # Semitones: a bass that goes no further moves by step.
        STEP = 2

        # G3. From here on up, two notes next to each other are a color and not a blur.
        CLEAR = 55

        # What it costs a bass to lie a semitone above the lowest string.
        HEIGHT = 0.25

        # What it costs a note to go an octave away from where it was written, or from the tune if it lies over it.
        AWAY = 2.0

        # The seventh fret on the first string: a figure over the tune goes no higher.
        HIGHEST_OVER = 71

        # How many octaves up or down there are.
        OCTAVES = T.let((-3..3).to_a.freeze, T::Array[Integer])

        # What it costs that no hand reaches it under the tune. It would be left out, though an octave higher it
        # can nearly always be played.
        OUT_OF_REACH = 20.0

        # In ticks: after a longer wait a voice starts anew.
        REST = 96

        # What a note between the tune and the bass is => what it costs the solver to leave it out: a pedal that
        # comes between the notes of the tune, a bell over it, a note of the tune's figure, one without which the accompaniment would
        # stop, one of an inner voice, one that is new to the chord, one that drones, and one that is in it already.
        PRICES = T.let(
          {pedal: 16, bell: 20, figure: 14, step: 20, line: 12, new: 9, drone: 4, doubled: 1}.freeze,
          T::Hash[Symbol, Integer]
        )

        # In ticks: a figure goes on if its next note comes as soon as this. What comes sooner than a sixteenth is an
        # ornament.
        QUICK = T.let(BEAT / 2, Integer)
        ORNAMENT = T.let(BEAT / 4, Integer)

        # The same for a bass, and for one that begins a measure. That one is in no voice, and costs as much as one that
        # falls silent and comes back.
        BASS_PRICE = 20
        FIRST_BASS_PRICE = T.let(BASS_PRICE + 2 * Guitar::Solver::STUTTER.to_i, Integer)

        # The same for an inner note in a duet, where the other guitar fills in too.
        DUET_PRICE = 4

        T::Sig::WithoutRuntime.sig do
          params(
            tune: Line,
            played: Line,
            measures: T::Array[Songs::Measure],
            shift: Integer,
            lowest: Integer,
            reach: Reach,
            homes: T::Array[Integer],
            figure: T::Set[Strike],
            over: T::Set[Strike],
            bells: T::Hash[Strike, T.nilable(Integer)],
            still: T::Set[Strike],
            lines: T::Array[T::Array[Span]]
          )
            .void
        end
        def initialize(
          tune,
          played:,
          measures:,
          shift:,
          lowest:,
          reach:,
          homes:,
          figure: Set.new,
          over: Set.new,
          bells: {},
          still: Set.new,
          lines: []
        )
          @homes = homes
          @shift = shift
          @in_figure = figure
          @over = over
          @bell_octaves = bells
          @still = still
          @reach = reach
          @lines = lines
          @tune = T.let(Melody.new(tune), Melody)
          @played = played
          @measures = measures
          @lowest = lowest
          @ceiling = T.let(BASS_BELOW + [shift, 0].max, Integer)
          @pedals = T.let(pedals, T::Hash[Integer, Sounding])
          @struck = T.let(played.group_by(&:start).sort.to_h, T::Hash[Integer, Line])
        end

        # Rings for a measure at most.
        T::Sig::WithoutRuntime.sig { returns(Line) }
        def bass
          @bass ||= T.let(ringing([*walking, *lonely(walking)].sort_by(&:start)), T.nilable(Line))
        end

        # What it costs the solver to leave a bass out.
        T::Sig::WithoutRuntime.sig { params(note: Sounding).returns(Integer) }
        def bass_price(note) = first?(note) ? FIRST_BASS_PRICE : BASS_PRICE

        # The most that should stay under each note of the tune, and what each is, by the names in PRICES.
        T::Sig::WithoutRuntime.sig { params(most: Integer).returns(T::Array[[Sounding, Symbol]]) }
        def inner(most:)
          @inner ||= T.let({}, T.nilable(T::Hash[Integer, T::Array[[Sounding, Symbol]]]))
          @inner[most] ||= @struck.flat_map do |tick, notes|
            pedal = @pedals[tick]
            next [[pedal, :pedal]] if pedal

            high, others = between(notes, tick:).partition { |_, role| role == :bell }
            [*high, *stepping(others.first(most), tick:)]
          end
        end

        # The bells over the tune, where they are now.
        T::Sig::WithoutRuntime.sig { returns(T::Set[Strike]) }
        def bells
          @bells ||= T.let(
            @bell_octaves
              .filter_map { |(start, pitch), octave|
                [start, pitch + @shift + OCTAVE * octave] if octave
              }
              .to_set,
            T.nilable(T::Set[Strike])
          )
        end

        # Each note that accompanies => which voice it is in. After a rest a voice is another one, since it may
        # come back or not.
        T::Sig::WithoutRuntime.sig { returns(T::Hash[Strike, Integer]) }
        def voices
          @voices ||= T.let(
            begin
              own = bass.select { |note| first?(note) }.to_set { |note| [note.start, note.pitch] }
              numbered.reject { |strike, _| own.include?(strike) }
            end,
            T.nilable(T::Hash[Strike, Integer])
          )
        end

        # The notes that belong to the figure of the tune, where they are now.
        T::Sig::WithoutRuntime.sig { returns(T::Set[Strike]) }
        def figure
          @figure ||= T.let(
            @played.zip(@homes).select { |note, home| figure?(note, home: T.must(home)) }.to_set { |note, _|
              [note.start, note.pitch]
            },
            T.nilable(T::Set[Strike])
          )
        end

        private

        T::Sig::WithoutRuntime.sig { returns(T::Hash[Strike, Integer]) }
        def numbered
          phrases = placed.flat_map { |line|
            line.slice_when { |(one, _), (other, _)| other.first - one[1] > REST }.to_a
          }
          phrases.each_with_index.with_object({}) do |(phrase, voice), found|
            phrase.each { |(start, _, _), place| found[[start, place]] ||= voice if place }
          end
        end

        # They stay where they were written, though they may be above the tune.
        T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, Sounding]) }
        def pedals
          found = Voices::Pedals.in([*@tune.notes, *@played].map(&:span)) - @tune.strikes
          @played.select { |note| found.include?([note.start, note.pitch]) }.to_h { |note| [note.start, note] }
        end

        T::Sig::WithoutRuntime.sig { returns(T::Set[Strike]) }
        def drones
          @drones ||= T.let(
            Voices::Drones.in(@played.map(&:span).reject { |start, _, pitch| @tune.strikes.include?([start, pitch]) }),
            T.nilable(T::Set[Strike])
          )
        end

        # The lowest note at each moment, unless a lower one still sounds.
        T::Sig::WithoutRuntime.sig { returns(Line) }
        def walking
          @walking ||= T.let(
            lowest_notes.filter_map { |note|
              pitch = within_reach(note)
              Sounding.new(start: note.start, stop: note.start + BAR, pitch:) if pitch
            },
            T.nilable(Line)
          )
        end

        # Whether a measure begins with it.
        T::Sig::WithoutRuntime.sig { params(note: Sounding).returns(T::Boolean) }
        def first?(note)
          @firsts ||= T.let(@measures.to_set(&:start), T.nilable(T::Set[Integer]))
          @firsts.include?(note.start)
        end

        # Where a bass goes. If no hand that holds the tune gets to one that begins a measure, it is an octave higher
        # rather than left out, unless that would tear it from one a step away.
        T::Sig::WithoutRuntime.sig { params(note: Sounding).returns(T.nilable(Integer)) }
        def within_reach(note)
          pitch = deep[note.span] || grounds[note.span]
          return pitch if pitch.nil? || !first?(note) || room?(pitch, tick: note.start)
          return pitch unless walks.include?([note])

          room?(pitch + OCTAVE, tick: note.start) ? pitch + OCTAVE : pitch
        end

        # Basses that go as low as they were written, though what is around them went up. Those that are a step apart
        # stay so: all of them go there, or none.
        T::Sig::WithoutRuntime.sig { returns(T::Hash[Span, Integer]) }
        def deep
          @deep ||= T.let(
            begin
              low = walks.select { |walk| walk.any? { |note| first?(note) } }.map { |walk|
                walk.map { |note| [note, T.must(written_pitches[note.span])] }
              }
              low = low.select { |walk| walk.all? { |note, pitch| room?(pitch, tick: note.start) } }
              low.flatten(1).to_h { |note, pitch| [note.span, [pitch, grounds[note.span] || pitch].min] }
            end,
            T.nilable(T::Hash[Span, Integer])
          )
        end

        # The basses in groups that move by step.
        T::Sig::WithoutRuntime.sig { returns(T::Set[Line]) }
        def walks
          @walks ||= T.let(
            lowest_notes.slice_when { |one, other| (one.pitch - other.pitch).abs > STEP }.to_set,
            T.nilable(T::Set[Line])
          )
        end

        # Whether a bass can be played there.
        T::Sig::WithoutRuntime.sig { params(pitch: Integer, tick: Integer).returns(T::Boolean) }
        def room?(pitch, tick:) = fits?(pitch, tick:) && reached?(pitch, tick:)

        # Note => its pitch before it moved with the tune.
        T::Sig::WithoutRuntime.sig { returns(T::Hash[Span, Integer]) }
        def written_pitches
          @written_pitches ||= T.let(
            @played.zip(@homes).to_h { |note, home| [note.span, note.pitch - OCTAVE * T.must(home)] },
            T.nilable(T::Hash[Span, Integer])
          )
        end

        T::Sig::WithoutRuntime.sig { returns(Line) }
        def lowest_notes
          @lowest_notes ||= T.let(found_lowest, T.nilable(Line))
        end

        T::Sig::WithoutRuntime.sig { returns(Line) }
        def found_lowest
          @struck.filter_map do |tick, notes|
            next if @pedals.key?(tick)

            low = notes.reject { |note| running.include?([note.start, note.pitch]) }.min_by(&:pitch)
            low if low && bass?(low)
          end
        end

        # Whether it is low enough for one, with nothing lower still sounding.
        T::Sig::WithoutRuntime.sig { params(low: Sounding).returns(T::Boolean) }
        def bass?(low)
          return false if low.pitch >= @ceiling || @tune.struck_at(low.start).include?(low.pitch)

          @played.none? { |note| note.start < low.start && note.at?(low.start) && note.pitch < low.pitch }
        end

        # The notes of figures over the tune, where they are now.
        T::Sig::WithoutRuntime.sig { returns(T::Set[Strike]) }
        def running
          @running ||= T.let(
            @played.zip(@homes).select { |note, home| over?(note, home: T.must(home)) }.to_set { |note, _|
              [note.start, note.pitch]
            },
            T.nilable(T::Set[Strike])
          )
        end

        T::Sig::WithoutRuntime.sig { params(note: Sounding, home: Integer).returns(T::Boolean) }
        def figure?(note, home:) = @in_figure.include?(written(note, home:))

        # Whether it runs through a broken chord over the tune, or is a bell there.
        T::Sig::WithoutRuntime.sig { params(note: Sounding, home: Integer).returns(T::Boolean) }
        def over?(note, home:)
          strike = written(note, home:)
          @over.include?(strike) || @bell_octaves.key?(strike)
        end

        # Where it was before it moved with the tune.
        T::Sig::WithoutRuntime.sig { params(note: Sounding, home: Integer).returns(Strike) }
        def written(note, home:) = [note.start, note.pitch - @shift - OCTAVE * home]

        # Where a note goes, or nil if there is no room for it among its neighbors.
        T::Sig::WithoutRuntime.sig { params(note: Sounding).returns(T.nilable(Integer)) }
        def place_of(note) = places[note.span]

        # Note => its pitch in the octave that it shares with those around it, once the bass is known. What would
        # lie under a bass that sounds turns the chord over, so it goes elsewhere or nowhere.
        T::Sig::WithoutRuntime.sig { returns(T::Hash[Span, T.nilable(Integer)]) }
        def places
          @places ||= T.let(
            begin
              rung = @struck.keys.to_h { |tick| [tick, bass_under(tick)&.pitch] }
              low = lowest_notes.to_set(&:span)
              settled { |note, home, choices|
                ground = rung[note.start]
                next choices if ground.nil? || low.include?(note.span) || @pedals[note.start] == note || doubles?(note)

                choices.select { |octave, _| note.pitch + OCTAVE * (octave - home) > ground }
              }
            end,
            T.nilable(T::Hash[Span, T.nilable(Integer)])
          )
        end

        # The bass that still sounds at a moment. One from the measure before gives way to whatever begins this one.
        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(T.nilable(Sounding)) }
        def bass_under(tick)
          low = Bells.last_of(bass, tick:)
          low if low && low.at?(tick) && low.start >= Songs::Measure.at(@measures, tick:).start
        end

        # The same before that, to find the bass.
        T::Sig::WithoutRuntime.sig { returns(T::Hash[Span, T.nilable(Integer)]) }
        def grounds
          @grounds ||= T.let(settled { |_, _, choices| choices }, T.nilable(T::Hash[Span, T.nilable(Integer)]))
        end

        # The block says which of its choices a note may have. home is how many octaves the tune moved there.
        T::Sig::WithoutRuntime.sig {
          params(
            allowed: T.proc.params(note: Sounding, home: Integer, choices: Places::Choices).returns(Places::Choices)
          )
            .returns(T::Hash[Span, T.nilable(Integer)])
        }
        def settled(&allowed)
          written = @played.zip(@homes).map { |note, home| note.up(-OCTAVE * T.must(home)) }
          choices = @played.zip(@homes).map { |note, home|
            allowed.call(note, T.must(home), choices_for(note, home: T.must(home)))
          }
          low = lowest_notes.select { |note| bottom?(note) }.to_set(&:span)
          keep = @played.each_index.select { |index| low.include?(@played.fetch(index).span) }.to_set
          octaves = Places.new(written, choices:, keep:).call
          @played.each_with_index.to_h { |note, index|
            [note.span, octaves.fetch(index)&.then { |octave| written.fetch(index).pitch + OCTAVE * octave }]
          }
        end

        # Whether it is the bottom of what is around it, and not a note that comes between those of the bass. What a
        # measure begins with always is.
        T::Sig::WithoutRuntime.sig { params(note: Sounding).returns(T::Boolean) }
        def bottom?(note)
          return true if first?(note)

          (note.start - BEAT..note.start + BEAT).none? { |tick|
            @struck.fetch(tick, []).any? { |other| other.pitch < note.pitch - Places::CLOSE }
          }
        end

        # Octaves from where it was written, and what each costs. home is how many the tune moved there.
        T::Sig::WithoutRuntime.sig { params(note: Sounding, home: Integer).returns(Places::Choices) }
        def choices_for(note, home:)
          # It moves with the tune, whatever is around it, and a note that comes between all the others stays put.
          return note.pitch >= @lowest ? {home => 0.0} : {} if figure?(note, home:) || @pedals[note.start] == note

          strike = written(note, home:)
          return [@bell_octaves[strike]].compact.to_h { |octave| [octave, 0.0] } if @bell_octaves.key?(strike)

          # The tune has a place already, and no say in where the others go.
          return {} if @tune.struck_at(note.start).include?(note.pitch)

          over?(note, home:) ? above_tune(note, home:) : under_tune(note, home:)
        end

        # Between the lowest string and the tune, where a hand can get to it.
        T::Sig::WithoutRuntime.sig { params(note: Sounding, home: Integer).returns(Places::Choices) }
        def under_tune(note, home:)
          low = lowest_notes.include?(note)
          fitting = OCTAVES.select { |by| fits?(note.pitch + OCTAVE * by, tick: note.start) }
          fitting = fitting.min(1) if low && bare?(note)
          fitting.to_h do |by|
            pitch = note.pitch + OCTAVE * by
            deep = low ? HEIGHT * (pitch - @lowest) : 0.0
            deep += OUT_OF_REACH unless reached?(pitch, tick: note.start)
            [home + by, AWAY * (home + by).abs + deep]
          end
        end

        # Whether it has the name of the tune's note there. Lower down that only makes the tune fuller.
        T::Sig::WithoutRuntime.sig { params(note: Sounding).returns(T::Boolean) }
        def doubles?(note) = @tune.at(note.start)&.then { |top| ((top.pitch - note.pitch) % OCTAVE).zero? } || false

        # A figure over the tune stays over it, in the frets that are easy. If those are all too low, one that only repeats goes
        # under it.
        T::Sig::WithoutRuntime.sig { params(note: Sounding, home: Integer).returns(Places::Choices) }
        def above_tune(note, home:)
          floor = @tune.at(note.start)&.pitch || @lowest
          fitting = OCTAVES.select { |by| (note.pitch + OCTAVE * by).between?(floor + CLEARANCE, HIGHEST_OVER) }
          return under_tune(note, home:) if fitting.empty? && @still.include?(written(note, home:))

          fitting.to_h { |by| [home + by, AWAY * by.abs] }
        end

        # Whether there is room for it over the lowest string and under the tune.
        T::Sig::WithoutRuntime.sig { params(pitch: Integer, tick: Integer).returns(T::Boolean) }
        def fits?(pitch, tick:)
          top = @tune.heard_at(tick)&.pitch || @ceiling + OCTAVE
          pitch >= @lowest && (pitch <= top - CLEARANCE || (pitch >= CLEAR && pitch < top))
        end

        # Whether a hand that holds the tune, or strikes a bell over it, can get to it.
        T::Sig::WithoutRuntime.sig { params(pitch: Integer, tick: Integer).returns(T::Boolean) }
        def reached?(pitch, tick:)
          @bells_at ||= T.let(bells.group_by(&:first), T.nilable(T::Hash[Integer, T::Array[Strike]]))
          tops = [@tune.at(tick)&.pitch, *@bells_at.fetch(tick, []).map(&:last)].compact
          tops.all? { |top| @reach.both?(pitch, top) }
        end

        # Whether it is in a passage where nothing but the same note is struck in other octaves. A single
        # moment like that is chance.
        T::Sig::WithoutRuntime.sig { params(note: Sounding).returns(T::Boolean) }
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

        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(T::Boolean) }
        def octaves?(tick)
          together = [*@struck.fetch(tick), @tune.at(tick)].compact.map(&:pitch)
          together.uniq.size > 1 && together.uniq { |pitch| pitch % OCTAVE }.one?
        end

        # A measure with nothing else in it keeps its lowest note.
        T::Sig::WithoutRuntime.sig { params(line: Line).returns(Line) }
        def lonely(line)
          silent = @measures.reject { |measure|
            [*@tune.notes, *line].any? { |note| measure.include?(note.start) }
          }
          silent.filter_map do |measure|
            low = @played.select { |note| measure.include?(note.start) }.min_by(&:pitch)
            Sounding.new(start: low.start, stop: low.stop, pitch: in_range(low.pitch)) if low
          end
        end

        T::Sig::WithoutRuntime.sig { params(line: Line).returns(Line) }
        def ringing(line)
          finish = [*@played, *@tune.notes].map(&:stop).max || 0
          stops = [*line.drop(1).map(&:start), finish]
          line.zip(stops).map { |note, stop| note.until([T.must(stop), finish].min) }
        end

        T::Sig::WithoutRuntime.sig { params(pitch: Integer).returns(Integer) }
        def in_range(pitch)
          pitch += OCTAVE while pitch < @lowest
          pitch
        end

        # What fits under the tune at one moment, new names first, and high before low.
        T::Sig::WithoutRuntime.sig { params(notes: Line, tick: Integer).returns(T::Array[[Sounding, Symbol]]) }
        def between(notes, tick:)
          top, low = @tune.at(tick)&.pitch, bass_at(tick)&.pitch
          fitting = left_over(notes, tick:, low:).filter_map { |note|
            pitch = place_of(note)
            Sounding.new(start: tick, stop: note.stop, pitch:) if pitch && clear?(pitch, over: low)
          }
          names = [top, low].compact.map { |pitch| pitch % OCTAVE }
          with_roles(
            fitting.uniq { |note| note.pitch % OCTAVE },
            names:,
            line: singing.fetch(tick, []),
            drones: drones_at(tick, notes:)
          )
        end

        # A figure goes on in a note that is struck alone, and has a hole without it. So it is worth more than a
        # voice. With the price of one there were fewer basses in the end, since the hand moved about more.
        T::Sig::WithoutRuntime.sig {
          params(found: T::Array[[Sounding, Symbol]], tick: Integer).returns(T::Array[[Sounding, Symbol]])
        }
        def stepping(found, tick:)
          alone = @tune.struck_at(tick).empty? && bass_at(tick).nil? && quick?(tick)
          found.each_with_index.map do |(note, role), index|
            [note, alone && index.zero? && PRICES.fetch(role) < PRICES.fetch(:step) ? :step : role]
          end
        end

        # Whether something else was struck a moment ago.
        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(T::Boolean) }
        def quick?(tick)
          @ticks ||= T.let([*@struck.keys, *@tune.notes.map(&:start)].uniq.sort, T.nilable(T::Array[Integer]))
          index = @ticks.bsearch_index { |other| other >= tick }.to_i
          index.positive? && (tick - @ticks.fetch(index - 1)).between?(ORNAMENT, QUICK)
        end

        # The notes that are neither the tune nor the bass, which would only double themselves.
        T::Sig::WithoutRuntime.sig { params(notes: Line, tick: Integer, low: T.nilable(Integer)).returns(Line) }
        def left_over(notes, tick:, low:)
          under = notes.map(&:pitch).min if low
          notes.reject { |note| @tune.struck_at(tick).include?(note.pitch) || note.pitch == under }
        end

        # The names of the notes that drone there.
        T::Sig::WithoutRuntime.sig { params(tick: Integer, notes: Line).returns(T::Array[Integer]) }
        def drones_at(tick, notes:)
          notes.map(&:pitch).select { |pitch| drones.include?([tick, pitch]) }.map { |pitch| pitch % OCTAVE }
        end

        # names are those that the chord has already, line those of the inner voices, and drones those that
        # come back over and over. The dearest come first, and of those the highest.
        T::Sig::WithoutRuntime.sig do
          params(notes: Line, names: T::Array[Integer], line: T::Array[Integer], drones: T::Array[Integer])
            .returns(T::Array[[Sounding, Symbol]])
        end
        def with_roles(notes, names:, line:, drones:)
          kinds = {drone: drones, line: line, doubled: names}
          found = notes.map { |note|
            next [note, :bell] if bells.include?([note.start, note.pitch])
            next [note, :figure] if figure.include?([note.start, note.pitch])

            role, = kinds.find { |_, list| list.include?(note.pitch % OCTAVE) }
            [note, role || :new]
          }
          found.sort_by { |note, role| [-PRICES.fetch(role), -note.pitch] }
        end

        # Whether a note is far enough above the bass to be told from it. Low down that takes more.
        T::Sig::WithoutRuntime.sig { params(pitch: Integer, over: T.nilable(Integer)).returns(T::Boolean) }
        def clear?(pitch, over:)
          return true if over.nil? || (pitch >= CLEAR && pitch > over)

          pitch >= over + (over < LOW_BASS ? CLEARANCE_LOW : CLEARANCE)
        end

        # Tick => the names of the notes that a voice has there.
        T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, T::Array[Integer]]) }
        def singing
          @singing ||= T.let(
            placed.flatten(1).select(&:last).group_by { |(start, _, _), _| start }.transform_values { |notes|
              notes.map { |(_, _, pitch), _| pitch % OCTAVE }
            },
            T.nilable(T::Hash[Integer, T::Array[Integer]])
          )
        end

        # The notes of each line, with the pitch that they get.
        T::Sig::WithoutRuntime.sig { returns(T::Array[T::Array[[Span, T.nilable(Integer)]]]) }
        def placed
          @placed ||= T.let(
            begin
              found = @played.zip(@homes).to_h { |note, home|
                [[note.start, note.pitch - OCTAVE * T.must(home)], place_of(note)]
              }
              @lines.map { |line| line.map { |note| [note, found[[note.first, note.last]]] } }
            end,
            T.nilable(T::Array[T::Array[[Span, T.nilable(Integer)]]])
          )
        end

        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(T.nilable(Sounding)) }
        def bass_at(tick)
          @basses ||= T.let(bass.to_h { |note| [note.start, note] }, T.nilable(T::Hash[Integer, Sounding]))
          @basses[tick]
        end
      end
    end
  end
end
