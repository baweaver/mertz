# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module ArtSong
      # Turns voice, right hand and left hand into one guitar part.
      #
      # Every measure gets a lead, a bass and only as much harmony as the score has:
      #
      #   lead     the singer, an octave up. Where the singer rests, whichever hand of
      #            the piano has the moving line.
      #   counter  the right hand's own line, when it moves under a held sung note
      #   bass     the lowest left-hand note each half measure, and on other beats when
      #            it changes
      #   harmony  inner notes on strong beats, more of them where the piano is
      #            thicker; broken chords under long notes with nothing below them
      class Reduction
        extend T::Sig

        # The parts found in the score. plan says what each measure is, by its index.
        # fixed notes keep their octave. soft ones may be left out, at a price.
        class Roles < T::Struct
          const :notes, T::Array[Span]
          const :lead, T::Set[Strike]
          const :plan, T::Hash[Integer, String]
          const :fixed, T::Set[Strike]
          const :soft, T::Hash[Strike, Integer]
        end

        # The introduction: its notes, and which of them are the tune.
        class Introduction < T::Struct
          const :notes, T::Array[Span]
          const :melody, T::Set[Strike]
        end

        PIANO_LEADS = "piano leads"
        DUET = "duet"
        BROKEN_CHORDS = "voice over broken chords"

        # What it costs the solver to leave out each kind of note.
        COUNTER_PRICE = 24
        INNER_PRICE = 5
        BROKEN_CHORD_PRICE = 6

        # C5, when nothing leads yet
        USUAL_LEAD = 72

        # A3, where the inner voice begins
        LOWEST_INNER_START = 57

        # A note this much early still belongs to its beat.
        GRACE = T.let(BEAT / 4, Integer)

        # The bass.
        # G2, where the bass likes to be
        USUAL_BASS = 43

        # D#3
        HIGHEST_BASS = 51

        # In semitones, at least.
        ROOM_UNDER_LEAD = 4

        # A bass repeated this often in a measure is a drone.
        DRONE = 3

        # E5: the hand is up the neck
        TWELFTH_FRET = 76

        # B4
        SEVENTH_FRET = 71

        # Where the bass goes when the hand is up the neck.
        HIGH_BASS = T.let(52..61, T::Range[Integer])
        HIGH_BASS_TARGET = 56
        OPEN_BASSES = T.let(
          [Guitar::LOW_E, Guitar::OPEN_A, Guitar::OPEN_D].to_h { |pitch| [pitch % OCTAVE, pitch] }.freeze,
          T::Hash[Integer, Integer]
        )
        G = T.let(Guitar::OPEN_G % OCTAVE, Integer)

        # The introduction.
        INTRO_BASS = T.let(Guitar::LOW_E..Guitar::OPEN_D, T::Range[Integer])
        FIFTH_BELOW = 7
        THIRD_BELOW = 3

        # How many notes back still count as an echo.
        ECHO = 2

        # The piano's own tune.

        # Fades before it ends.
        LONG_NOTE = T.let(3 * BEAT, Integer)

        # How many different notes make a line a tune.
        TUNE_NOTES = 2
        COUNTER_NOTES = 3

        # How many notes off the beat make a line move.
        OFFBEATS = 2

        # Harmony.

        # Piano notes in a measure.
        THICK = 27
        FULL_CHORD = 3

        # D5: the harmony rises with the hand
        HIGH_LEAD = 74
        HARMONY_FLOOR = Guitar::OPEN_D
        HIGH_HARMONY_FLOOR = Guitar::OPEN_G
        ROOM_ABOVE_BASS = 3
        ROOM_BELOW_LEAD = 2

        # G#4
        BROKEN_CHORD_CEILING = 68

        # The returning verse falls where the first rose.
        FALLING_FROM = T.let(Rational(2, 3), Rational)

        sig { returns(T::Array[Span]) }
        attr_reader :voice

        sig { returns(T::Array[Span]) }
        attr_reader :right

        sig { returns(T::Array[Span]) }
        attr_reader :left

        # low_bars keeps the tune in the singer's own octave between two measures.
        sig do
          params(
            voice: T::Array[Span],
            right: T::Array[Span],
            left: T::Array[Span],
            shift: Integer,
            low_bars: T::Array[T.any(Integer, Float)]
          )
            .void
        end
        def initialize(voice:, right:, left:, shift: 0, low_bars: [])
          @voice = T.let(shifted(voice, by: shift), T::Array[Span])
          @right = T.let(shifted(right, by: shift), T::Array[Span])
          @left = T.let(shifted(left, by: shift), T::Array[Span])
          @piano = T.let(@right + @left, T::Array[Span])
          @low_bars = low_bars
          @finish = T.let(T.must((@piano + @voice).map { |_, stop, _| stop }.max), Integer)
          @bar_count = T.let(@finish.fdiv(BAR).ceil, Integer)
          @out = T.let([], T::Array[Span])
          @lead = T.let([], T::Array[Span])
          @lead_at = T.let({}, T::Hash[Integer, Integer])
          @bass = T.let([], T::Array[Strike])
          # Measures in which the singer sings.
          @sung = T.let([], T::Array[T::Boolean])
          @plan = T.let({}, T::Hash[Integer, String])
          @soft = T.let({}, T::Hash[Strike, Integer])
          @last_inner = T.let(LOWEST_INNER_START, Integer)
        end

        # The key of the whole song, as it will sound on the guitar.
        sig { returns(Theory::Key) }
        def key
          weights = Array.new(OCTAVE, 0.0)
          (voice + right + left).each { |start, stop, pitch| weights[pitch % OCTAVE] += stop - start }
          Theory::Key.from_weights(weights)
        end

        # When the measure starts in which the singer comes in. Everything before is
        # introduction.
        sig { returns(Integer) }
        def entry = T.must(voice.map(&:first).min) / BAR * BAR

        # The introduction as a solo: the piano's winding right-hand line, an octave
        # up, over one bass note a measure and the falling line that the left hand's
        # chords trace on beats 1 and 3.
        sig { returns(Introduction) }
        def introduction
          line = top_notes(right.select { |start, _, _| start < entry }).map { |tick, pitch|
            [tick, pitch + OCTAVE]
          }
          melody = line.to_set
          under = (0...entry).step(HALF).flat_map { |tick|
            intro_chord(tick, lead: line.to_h.fetch(tick, USUAL_LEAD))
          }
          notes = (connect(line, finish: entry) + under).uniq.sort
          Introduction.new(notes: without_echoes(notes, melody:), melody:)
        end

        # What goes under the introduction's tune: a bass on the first beat, and an inner
        # note if the left hand has a chord.
        sig { params(tick: Integer, lead: Integer).returns(T::Array[Span]) }
        def intro_chord(tick, lead:)
          chord = left.select { |start, _, _| start == tick }.map(&:last).sort
          return [] if chord.empty?

          bass = intro_bass(T.must(chord.first)) if (tick % BAR).zero?
          inner = intro_inner(T.must(chord.last), under: lead) if chord.size > 1
          notes = T.let([], T::Array[Span])
          notes << [tick, tick + BAR, bass] if bass
          notes << [tick, tick + HALF, inner] if inner
          notes
        end

        # The song itself.
        sig { returns(Roles) }
        def roles
          find_lead
          @out = @lead.dup
          find_bass
          fixed = strikes(@lead).to_set | @bass
          @bar_count.times do |bar|
            counter = @sung[bar] ? counter_melody(bar) : []
            add_inner_harmony(bar, counter:)
            add_broken_chords(bar) if counter.empty?
          end

          # This can add to the lead.
          write_last_chord
          lead = strikes(@lead).to_set
          Roles.new(notes: @out.uniq.sort, lead:, plan: @plan, fixed:, soft: @soft)
        end

        private

        # --- helpers -----------------------------------------------------------------

        sig { params(part: T::Array[Span], by: Integer).returns(T::Array[Span]) }
        def shifted(part, by:) = part.map { |start, stop, pitch| [start, stop, pitch + by] }

        sig { params(notes: T::Array[Span]).returns(T::Array[Strike]) }
        def strikes(notes) = notes.map { |start, _, pitch| [start, pitch] }

        sig { params(part: T::Array[Span], from: Integer, to: Integer).returns(T::Array[Span]) }
        def inside(part, from:, to:) = part.select { |start, _, _| start >= from && start < to }

        # The highest note struck at each moment, in order.
        sig { params(part: T::Array[Span]).returns(T::Array[Strike]) }
        def top_notes(part)
          part
            .group_by(&:first)
            .sort
            .map { |tick, struck| [tick, T.must(struck.map { |_, _, pitch| pitch }.max)] }
        end

        # The same, but a repeated note counts once: it isn't a tune.
        sig { params(part: T::Array[Span]).returns(T::Array[Strike]) }
        def top_line(part) = top_notes(part)
          .chunk_while { |(_, pitch), (_, following)| pitch == following }
          .map { |same| T.must(same.first) }

        # Holds each note until the next one, and the last until the finish.
        sig { params(line: T::Array[Strike], finish: Integer).returns(T::Array[Span]) }
        def connect(line, finish:)
          line.zip(line.drop(1)).map { |(tick, pitch), following|
            [tick, following ? following.first : finish, pitch]
          }
        end

        sig { params(tick: Integer).returns(Integer) }
        def lead_over(tick)
          @lead.reverse_each.find { |start, _, _| start <= tick }&.last || USUAL_LEAD
        end

        sig { params(tick: Integer).returns(Integer) }
        def bass_under(tick) = @bass.reverse_each.find { |start, _| start <= tick }&.last || Guitar::LOW_E

        # Pitches of the harmony that fit between the bass and the lead.
        sig do
          params(
            tick: Integer,
            pitch_classes: T::Array[Integer],
            ceiling: Integer
          )
            .returns(T::Array[Integer])
        end
        def between_voices(tick, pitch_classes:, ceiling: Theory::Semitones::HIGHEST_PITCH)
          lead = lead_over(tick)
          floor = lead >= HIGH_LEAD ? HIGH_HARMONY_FLOOR : HARMONY_FLOOR
          lowest = [floor, bass_under(tick) + ROOM_ABOVE_BASS].max
          (lowest...[lead - ROOM_BELOW_LEAD, ceiling].min).select do |pitch|
            pitch_classes.include?(pitch % OCTAVE) && !Theory::Semitones.semitone_apart?(lead, pitch)
          end
        end

        # --- the introduction --------------------------------------------------------

        sig { params(pitch: Integer).returns(T.nilable(Integer)) }
        def intro_bass(pitch)
          Theory::Semitones.nearest(pitch, target: Guitar::LOW_E, low: INTRO_BASS.begin, high: INTRO_BASS.end)
        end

        sig { params(pitch: Integer, under: Integer).returns(T.nilable(Integer)) }
        def intro_inner(pitch, under:) = Theory::Semitones.nearest(
          pitch,
          target: under - FIFTH_BELOW,
          low: Guitar::OPEN_D,
          high: under - THIRD_BELOW
        )

        # Drops a fill that only repeats one of the last notes heard.
        sig { params(notes: T::Array[Span], melody: T::Set[Strike]).returns(T::Array[Span]) }
        def without_echoes(notes, melody:)
          recent = T.let([], T::Array[Integer])
          notes.reject do |start, _, pitch|
            # The bass may repeat itself.
            next false if pitch <= Guitar::OPEN_G
            next true if recent.last(ECHO).include?(pitch) && !melody.include?([start, pitch])

            recent << pitch
            false
          end
        end

        # --- the lead ----------------------------------------------------------------

        sig { void }
        def find_lead
          sung = singer_an_octave_up
          lead = sung.dup
          halves_without(sung).slice_when { |half, following| following != half + 1 }.each do |halves|
            lead.concat(piano_lead(from: halves.first * HALF, to: (halves.last + 1) * HALF))
          end

          lead.concat(struck_again(lead.sort, sung:))
          line = lead.sort.map { |start, _, pitch| [start, pitch] }
          @lead = connect(line, finish: @finish).map { |start, stop, pitch|
            [start, [stop, start + BAR].min, pitch]
          }
          @lead_at = line.to_h
        end

        sig { returns(T::Array[Span]) }
        def singer_an_octave_up
          low, high = @low_bars.minmax
          voice.map do |start, stop, pitch|
            measure = start.fdiv(BAR) + 1
            stays = low && high && measure >= low && measure < high
            [start, stop, stays ? pitch : pitch + OCTAVE]
          end
        end

        # Half measures without the singer, by number, where at least two come
        # together. Also notes which measures are sung.
        sig { params(sung: T::Array[Span]).returns(T::Array[Integer]) }
        def halves_without(sung)
          free = (0...2 * @bar_count).select { |half|
            inside(sung, from: half * HALF, to: (half + 1) * HALF).empty?
          }
          alone = free.select { |half| free.include?(half - 1) || free.include?(half + 1) }
          @sung = Array.new(@bar_count) { |bar|
            !(alone.include?(2 * bar) &&
              alone.include?(2 * bar + 1))
          }
          alone
        end

        # A plucked note fades, so one held past the barline is struck again there.
        sig { params(lead: T::Array[Span], sung: T::Array[Span]).returns(T::Array[Span]) }
        def struck_again(lead, sung:)
          Common::Neighbors.in(lead).filter_map do |(start, _, pitch), (following, _, _)|
            barline = (start / BAR + 1) * BAR
            long = following - start > LONG_NOTE && barline < following && following - barline >= BEAT
            [barline, following, pitch] if long && sung.any? { |tick, _, _| tick == start }
          end
        end

        # Whichever hand has the tune, measure by measure.
        sig { params(from: Integer, to: Integer).returns(T::Array[Span]) }
        def piano_lead(from:, to:)
          line = T.let([], T::Array[Strike])
          tick = from
          while tick < to
            stop = [to, (tick / BAR + 1) * BAR].min
            high = top_line(inside(right, from: tick, to: stop))
            low = top_line(inside(left, from: tick, to: stop))
            line += !tune?(high) && tune?(low) ? low : high
            @plan[tick / BAR] = PIANO_LEADS if stop - tick == BAR
            tick = stop
          end

          raise_to_lead(connect(line, finish: to))
        end

        sig { params(line: T::Array[Strike]).returns(T::Boolean) }
        def tune?(line) = line.map(&:last).uniq.size >= TUNE_NOTES

        # Up an octave if it stays in reach. Low chord tones are not the tune, so they go.
        sig { params(line: T::Array[Span]).returns(T::Array[Span]) }
        def raise_to_lead(line)
          return line if line.empty? || T.must(line.map(&:last).max) + OCTAVE > TWELFTH_FRET

          shifted(line, by: OCTAVE).select { |_, _, pitch| pitch >= Guitar::OPEN_D }
        end

        # --- the bass ----------------------------------------------------------------

        sig { void }
        def find_bass
          last = USUAL_BASS
          (0...@finish).step(BEAT) do |tick|
            written = written_bass(tick) or next
            pitch = place_bass(written, tick:, last:) or next
            next if @bass.any? && pitch == T.must(@bass.last).last && tick % BAR != 0

            @bass << [tick, pitch]
            last = pitch
          end

          @out.concat(
            connect(@bass, finish: @finish).map { |start, stop, pitch|
              [start, [stop, start + BAR].min, pitch]
            }
          )
        end

        # The lowest left-hand note at a beat. Between half measures it only counts if
        # it isn't a drone that is already sounding.
        sig { params(tick: Integer).returns(T.nilable(Integer)) }
        def written_bass(tick)
          return lowest(inside(left, from: tick - GRACE, to: tick + HALF)) if (tick % HALF).zero?

          low = lowest(inside(left, from: tick, to: tick + 1)) or return
          bar = tick / BAR * BAR
          repeats = inside(left, from: bar, to: bar + BAR).count { |_, _, pitch| pitch == low }
          low if repeats < DRONE
        end

        sig { params(notes: T::Array[Span]).returns(T.nilable(Integer)) }
        def lowest(notes) = notes.map(&:last).min

        # Puts a bass note in an octave the hand can reach from where the lead is.
        sig { params(pitch: Integer, tick: Integer, last: Integer).returns(T.nilable(Integer)) }
        def place_bass(pitch, tick:, last:)
          lead = inside(@lead, from: tick, to: tick + BEAT).map(&:last).max || lead_over(tick)
          if lead >= TWELFTH_FRET
            open = OPEN_BASSES[pitch % OCTAVE]
            return open ||
              Theory::Semitones.nearest(
                pitch,
                target: HIGH_BASS_TARGET,
                low: HIGH_BASS.begin,
                high: HIGH_BASS.end
              )
          end
          # Low G is out of reach.
          return Guitar::OPEN_G if lead >= SEVENTH_FRET && pitch % OCTAVE == G

          ceiling = [HIGHEST_BASS, lead_over(tick) - ROOM_UNDER_LEAD].min
          Theory::Semitones.nearest(pitch, target: (last + USUAL_BASS) / 2.0, low: Guitar::LOW_E, high: ceiling)
        end

        # --- inner voices ------------------------------------------------------------

        # The right hand's line under the singer, if it has one.
        sig { params(bar: Integer).returns(T::Array[Strike]) }
        def counter_melody(bar)
          first, last = bar * BAR, (bar + 1) * BAR
          line = top_line(inside(right, from: first, to: last))
          return [] unless moving?(line)

          fits_above = line.all? { |tick, pitch| pitch + OCTAVE < lead_over(tick) - SEMITONE }
          line = line.map { |tick, pitch| [tick, pitch + OCTAVE] } if fits_above
          counter = line.select { |tick, pitch| !@lead_at.key?(tick) && clear?(tick, pitch:) }
          @plan[bar] = DUET
          @out.concat(connect(counter, finish: last))
          counter.each { |note| @soft[note] = COUNTER_PRICE }
          counter
        end

        # Whether a line is a tune, and not just the top of some chords.
        sig { params(line: T::Array[Strike]).returns(T::Boolean) }
        def moving?(line)
          offbeats = line.count { |tick, _| tick % BEAT != 0 }
          offbeats >= OFFBEATS && line.map(&:last).uniq.size >= COUNTER_NOTES
        end

        # Whether there is room for a note between the tune and the bass.
        sig { params(tick: Integer, pitch: Integer).returns(T::Boolean) }
        def clear?(tick, pitch:)
          pitch < lead_over(tick) - SEMITONE && pitch >= bass_under(tick) + ROOM_ABOVE_BASS
        end

        sig { params(bar: Integer, counter: T::Array[Strike]).void }
        def add_inner_harmony(bar, counter:)
          first = bar * BAR
          sung = T.must(@sung[bar])
          thick = sung && inside(@piano, from: first, to: first + BAR).size >= THICK
          (first...first + BAR).step(thick ? BEAT : HALF) do |tick|
            struck = inside(@piano, from: tick, to: tick + (sung ? EIGHTH : BEAT))
            struck = struck.map { |_, _, pitch| pitch % OCTAVE }.uniq
            full = thick || (tick == first && struck.size >= FULL_CHORD)
            pitch_classes = struck - taken(tick, counter:)
            add_inner_notes(tick, pitch_classes:, count: full && !busy?(tick) ? 2 : 1)
          end
        end

        # Whether the lead moves during a beat.
        sig { params(tick: Integer).returns(T::Boolean) }
        def busy?(tick)
          @lead_at.keys.count { |start| start > tick && start < tick + BEAT } >= OFFBEATS
        end

        # The pitch classes that other voices have at a moment. Giving away the
        # counter-melody's next note would spoil it.
        sig { params(tick: Integer, counter: T::Array[Strike]).returns(T::Array[Integer]) }
        def taken(tick, counter:)
          coming = counter.select { |start, _| start > tick && start <= tick + EIGHTH }.map(&:last)
          [@lead_at[tick], bass_under(tick), *coming].compact.map { |pitch| pitch % OCTAVE }
        end

        # Each note goes as near as it can to the last one.
        sig { params(tick: Integer, pitch_classes: T::Array[Integer], count: Integer).void }
        def add_inner_notes(tick, pitch_classes:, count:)
          count.times do
            pitch = between_voices(tick, pitch_classes:).min_by { |choice|
              (choice - @last_inner).abs
            } or
              return
            @out << [tick, tick + BEAT, pitch]
            @soft[[tick, pitch]] = INNER_PRICE
            @last_inner = pitch
            pitch_classes -= [pitch % OCTAVE]
          end
        end

        # A chord spread over eighth notes while the lead holds.
        sig { params(bar: Integer).void }
        def add_broken_chords(bar)
          first = bar * BAR
          falling = bar >= (@bar_count * FALLING_FROM).floor
          previous = T.let(nil, T.nilable(Integer))
          (first...first + BAR).step(EIGHTH) do |tick|
            next unless room_for_broken_chord?(tick)

            steps = between_voices(tick, pitch_classes: ringing(tick), ceiling: BROKEN_CHORD_CEILING)
            steps = steps.reverse if falling
            # No echoes.
            steps -= [previous, @lead.find { |start, _, _| start > tick }&.last]
            next if steps.empty?

            previous = T.must(steps[(tick - first) / BEAT % steps.size])
            @out << [tick, tick + HALF, previous]
            @soft[[tick, previous]] = BROKEN_CHORD_PRICE
          end

          @plan[bar] ||= BROKEN_CHORDS
        end

        # The pitch classes that the piano is holding, or only just let go of.
        sig { params(tick: Integer).returns(T::Array[Integer]) }
        def ringing(tick)
          held = @piano.select { |start, stop, _| start <= tick && tick < [stop, start + HALF].max }
          held.map { |_, _, pitch| pitch % OCTAVE }
        end

        # Whether the lead is holding a long note and nothing else starts here.
        sig { params(tick: Integer).returns(T::Boolean) }
        def room_for_broken_chord?(tick)
          return false if @lead_at.key?(tick)
          return false if (tick % BEAT).zero? && @out.any? { |start, _, _| start == tick }

          start, stop, = @lead.reverse_each.find { |from, _, _| from <= tick }
          !start.nil? && stop - start >= BEAT
        end

        # Lets the last chord be a chord.
        sig { void }
        def write_last_chord
          last = T.must(@piano.map(&:first).max)
          return if last < @finish - BAR

          chord = @piano.select { |start, _, _| start == last }.map { |_, _, pitch| pitch }.uniq.sort
          @out = @out.select { |start, _, _| start < last } +
            chord.map { |pitch| [last, @finish, pitch] }
          @lead = @lead.select { |start, _, _| start < last } + [[last, @finish, T.must(chord.last)]]
        end
      end
    end
  end
end
