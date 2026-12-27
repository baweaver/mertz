# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module ArtSong
      # Weight for a lament: a deep bass that rocks between a root and its fifth or
      # octave, chords as full as the score is at that point, and arpeggios climbing
      # out of the bass, as in Rachmaninoff's left hand. Everything it adds is soft,
      # so the solver drops whatever would spoil the line.
      class Lament
        extend T::Sig

        # What it costs the solver to leave out each kind of note.
        OPEN_BASS_PRICE = 9
        BASS_PRICE = 7
        FULL_CHORD_PRICE = 7
        CHORD_PRICE = 3
        ARPEGGIO_PRICE = 4

        # Piano notes in a measure => notes to add to a chord, from the thickest down.
        FULLNESS = T.let({27 => 4, 16 => 3, 9 => 2}.freeze, T::Hash[Integer, Integer])
        THICK = 27

        # How many tune notes in a beat leave no room for chords.
        RUSH = 3

        # How many ways to hold each chord to compare.
        HOPEFUL_SHAPES = 3

        # For each fret between the hand and the tune.
        AWAY_FROM_TUNE = 0.5

        # What each added note is worth, on top of its price.
        NOTE_WORTH = 0.5

        # The bass.
        FIRST_BASS = Guitar::LOW_E

        # F#2
        BASS_TARGET = 42

        # D#3
        HIGHEST_BASS = 51

        # Notes below this count as a bass.
        BASS_LIMIT = 52

        # A note below this needs nothing under it.
        DEEP_ENOUGH = 47

        # Nor does one that the hand has gone up the neck for.
        HIGH_FIXED_BASS = 53

        # In semitones.
        ROOM_UNDER_TUNE = 7
        ROOM_UNDER_CHORD = 5
        GRACE = T.let(BEAT / 4, Integer)

        # What answers the root after the downbeat, best first: semitones above it.
        STRONG_ANSWERS = T.let([12, 7, -5, 3].freeze, T::Array[Integer])
        WEAK_ANSWERS = T.let([7, -5, 8, 12].freeze, T::Array[Integer])

        EIGHTHS_IN_HALF = 4

        # Chords.
        # B2
        LOWEST_CHORD_NOTE = 47
        ROOM_ABOVE_BASS = 5
        ROOM_BELOW_TUNE = 2

        # Semitones between two added notes.
        SMALLEST_GAP = 3
        TOO_CLOSE = T.let([1, 2, 11, 13].freeze, T::Array[Integer])

        # C5, before the tune begins
        USUAL_TUNE = 72

        # Arpeggios.
        # D4: its harmony goes above it, like light over dark water
        LOW_TUNE = 62
        ROOM_ABOVE_TUNE = 4
        LIGHT_CEILING = 72
        LOWEST_ARPEGGIO = Guitar::OPEN_A

        # G#4
        ARPEGGIO_CEILING = 68
        GROUND_LIMIT = 56

        sig do
          params(
            draft: Draft,
            reduction: Reduction,
            tuning: T::Array[Integer],
            rules: T.nilable(Rules)
          )
            .void
        end
        def initialize(draft:, reduction:, tuning:, rules: nil)
          @draft = draft
          @tuning = tuning
          # To build only on what is sounding at each moment.
          @rules = rules
          @left = T.let(reduction.left, T::Array[Span])
          @piano = T.let(reduction.right + reduction.left, T::Array[Span])
          # The last measure is left as it is.
          @finish = T.let(T.must(draft.notes.map { |_, stop, _| stop }.max) - BAR, Integer)
          @tune = T.let(draft.melody.sort, T::Array[Strike])
          @tune_at = T.let(@tune.to_h, T::Hash[Integer, Integer])
          last = draft.notes.select { |start, _, _| start >= @finish }
          @keep = T.let(draft.keep | strikes(last), T::Set[Strike])
          @notes = T.let(structure, T::Array[Span])
          @placed = T.let(pitches_by_tick(@notes), T::Hash[Integer, T::Array[Integer]])
        end

        # Adds to the draft it was given.
        sig { void }
        def add
          last_low = FIRST_BASS
          root = T.let(nil, T.nilable(Integer))
          (0...@finish).step(BEAT) do |tick|
            weight = notes_in_measure(tick)
            bass = rocking_bass(tick, last_low:, root:)
            add_bass(tick, pitch: bass) if bass
            low = placed(tick).select { |pitch| pitch < BASS_LIMIT }.min
            last_low = low if low
            root = low if low && downbeat?(tick)
            fill_chord(tick, weight:) if placed(tick).any? && (strong?(tick) || weight >= THICK)
          end

          add_arpeggios
          @draft.notes = @notes.uniq.sort
        end

        private

        # The draft without the broken chords that this replaces.
        sig { returns(T::Array[Span]) }
        def structure
          @draft.soft = @draft.soft.reject { |_, price| price == Reduction::BROKEN_CHORD_PRICE }
          @draft.notes.select { |start, _, pitch| structural?([start, pitch]) }
        end

        # Grows a list for any tick that is asked for.
        sig { params(notes: T::Array[Span]).returns(T::Hash[Integer, T::Array[Integer]]) }
        def pitches_by_tick(notes)
          found = Hash.new { |all, tick| all[tick] = [] }
          notes.each { |start, _, pitch| found[start] << pitch }
          found
        end

        # --- helpers -----------------------------------------------------------------

        sig { params(tick: Integer).returns(T::Boolean) }
        def downbeat?(tick) = (tick % BAR).zero?

        # Beats 1 and 3.
        sig { params(tick: Integer).returns(T::Boolean) }
        def strong?(tick) = (tick % HALF).zero?

        # How long an added note lasts.
        sig { params(tick: Integer).returns(Integer) }
        def stroke(tick) = strong?(tick) ? HALF : BEAT

        # Pitches already struck at a moment.
        sig { params(tick: Integer).returns(T::Array[Integer]) }
        def placed(tick) = T.must(@placed[tick])

        sig { params(notes: T::Array[Span]).returns(T::Array[Strike]) }
        def strikes(notes) = notes.map { |start, _, pitch| [start, pitch] }

        sig { params(note: Strike).returns(T::Boolean) }
        def structural?(note)
          @draft.melody.include?(note) || @keep.include?(note) || @draft.soft.key?(note)
        end

        sig { params(tick: Integer).returns(Integer) }
        def tune_over(tick) = @tune.reverse_each.find { |start, _| start <= tick }&.last || USUAL_TUNE

        sig { params(from: Integer, to: Integer).returns(T::Array[Span]) }
        def piano_between(from:, to:) = @piano.select { |start, _, _| start >= from && start < to }

        sig { params(tick: Integer).returns(Integer) }
        def notes_in_measure(tick)
          bar = tick / BAR * BAR
          piano_between(from: bar, to: bar + BAR).size
        end

        sig { params(tick: Integer, stop: Integer, pitch: Integer, price: Integer).void }
        def add_note(tick, stop:, pitch:, price:)
          return if placed(tick).include?(pitch)

          placed(tick) << pitch
          @notes << [tick, stop, pitch]
          @draft.soft[[tick, pitch]] = price
        end

        # Pitch classes of the harmony here.
        sig { params(tick: Integer, span: Integer).returns(T::Array[Integer]) }
        def chord(tick, span:)
          rules = @rules
          rules ? rules.chord(tick) : written_chord(tick, span:)
        end

        # The piano's chords, or its single notes if it has none. An empty stretch
        # takes the chord before it, up to two measures back.
        sig { params(tick: Integer, span: Integer).returns(T::Array[Integer]) }
        def written_chord(tick, span:)
          earliest = [tick - 2 * BAR, 0].max
          (earliest..tick).step(BEAT).to_a.reverse_each do |from|
            struck = struck_between(from: from - GRACE, to: from + span)
            chords = struck.select { |pitches| pitches.size > 1 }
            next if chords.empty? && from - BEAT >= earliest

            return (chords.any? ? chords : struck).flatten.map { |pitch| pitch % OCTAVE }.uniq
          end

          []
        end

        # What the piano strikes at each moment of a stretch.
        sig { params(from: Integer, to: Integer).returns(T::Array[T::Array[Integer]]) }
        def struck_between(from:, to:)
          piano_between(from:, to:).group_by(&:first).values.map { |notes| notes.map(&:last).uniq }
        end

        sig { params(tick: Integer, pitch: Integer).void }
        def add_bass(tick, pitch:)
          price = @tuning.include?(pitch) ? OPEN_BASS_PRICE : BASS_PRICE
          add_note(tick, stop: tick + stroke(tick), pitch:, price:)
        end

        # --- the bass ----------------------------------------------------------------

        # The lowest note the piano has here, on a low string. After the downbeat it
        # answers the root rather than repeating it.
        sig do
          params(
            tick: Integer,
            last_low: Integer,
            root: T.nilable(Integer)
          )
            .returns(T.nilable(Integer))
        end
        def rocking_bass(tick, last_low:, root:)
          under = placed(tick) - [@tune_at[tick]]
          return if under.any? { |pitch| bass_already?(tick, pitch:) }

          pitch = written_bass(tick, last_low:) or return
          pitch = answer(pitch, tick:) if !downbeat?(tick) && pitch == root
          room = tune_over(tick) -
            pitch >= ROOM_UNDER_TUNE &&
            under.all? { |other| other - pitch >= ROOM_UNDER_CHORD }
          pitch if room
        end

        sig { params(tick: Integer, pitch: Integer).returns(T::Boolean) }
        def bass_already?(tick, pitch:)
          pitch < DEEP_ENOUGH || (pitch >= HIGH_FIXED_BASS && @keep.include?([tick, pitch]))
        end

        sig { params(tick: Integer, last_low: Integer).returns(T.nilable(Integer)) }
        def written_bass(tick, last_low:)
          low = @left
            .select { |start, _, _|
              start >= tick -
                GRACE &&
                start < tick +
                stroke(tick)
            }
            .map(&:last)
            .min
          low ? Theory::Semitones.nearest(low, target: BASS_TARGET, low: Guitar::LOW_E, high: HIGHEST_BASS) : last_low
        end

        # Another note of the chord to alternate with the root, or the root again.
        sig { params(root: Integer, tick: Integer).returns(Integer) }
        def answer(root, tick:)
          tones = chord(tick, span: HALF)
          answers = (strong?(tick) ? STRONG_ANSWERS : WEAK_ANSWERS).map { |step| root + step }
          answers.find { |pitch|
            pitch.between?(Guitar::LOW_E, HIGHEST_BASS) &&
              tones.include?(pitch % OCTAVE)
          } ||
            root
        end

        # --- chords ------------------------------------------------------------------

        # The fullest chord that fits under the tune, over the bass and in one hand.
        # weight is how many notes the piano has in this measure.
        sig { params(tick: Integer, weight: Integer).void }
        def fill_chord(tick, weight:)
          here = placed(tick).sort
          roof = @tune_at[tick] || tune_over(tick)
          price = weight >= THICK ? FULL_CHORD_PRICE : CHORD_PRICE
          most = [notes_to_add(tick, weight:), Guitar::Hand::STRINGS - here.size].min
          choices = chord_notes(tick, here:, roof:)
          options = (1..most).flat_map { |count| choices.combination(count).to_a }
          options = options.select { |notes| !crowded?(notes) && playable?(here | notes) }
          best = options.min_by { |notes|
            value_of(here | notes, roof:) - (price + NOTE_WORTH) * notes.size
          }
          best&.each { |pitch| add_note(tick, stop: tick + stroke(tick), pitch:, price:) }
        end

        # As many as the piano's texture suggests, fewer off the downbeat, and only one
        # when the tune is in a hurry.
        sig { params(tick: Integer, weight: Integer).returns(Integer) }
        def notes_to_add(tick, weight:)
          rush = @tune_at.keys.count { |start| start > tick && start < tick + BEAT } >= RUSH
          full = FULLNESS.find { |thickness, _| weight >= thickness }&.last || 1
          return 1 if rush

          downbeat?(tick) ? full : [1, full - 1].max
        end

        sig do
          params(
            tick: Integer,
            here: T::Array[Integer],
            roof: Integer
          )
            .returns(T::Array[Integer])
        end
        def chord_notes(tick, here:, roof:)
          tones = chord(tick, span: BEAT)
          lowest = [LOWEST_CHORD_NOTE, T.must(here.first) + ROOM_ABOVE_BASS].max
          (lowest...roof - ROOM_BELOW_TUNE).select do |pitch|
            tones.include?(pitch % OCTAVE) &&
              here.none? { |other| pitch == other || TOO_CLOSE.include?((pitch - other).abs) }
          end
        end

        sig { params(pitches: T::Array[Integer]).returns(T::Boolean) }
        def crowded?(pitches) = Common::Neighbors.in(pitches).any? { |low, high| high - low < SMALLEST_GAP }

        sig { params(pitches: T::Array[Integer]).returns(T::Array[Guitar::Hand::Shape]) }
        def shapes(pitches)
          Guitar::Hand.fitted.shapes_for(pitches.sort, tuning: @tuning).first(HOPEFUL_SHAPES)
        end

        sig { params(pitches: T::Array[Integer]).returns(T::Boolean) }
        def playable?(pitches) = shapes(pitches).any?

        # What the easiest way to hold a chord costs, near where the tune has the hand.
        sig { params(pitches: T::Array[Integer], roof: Integer).returns(Float) }
        def value_of(pitches, roof:)
          position = [1, roof - Guitar::HIGH_E - 2].max
          costs = shapes(pitches).map do |shape|
            hand = shape.hand
            shape.cost + (hand ? AWAY_FROM_TUNE * (hand - position).abs : 0)
          end

          T.must(costs.min)
        end

        # --- arpeggios ---------------------------------------------------------------

        # Rising from the bass while the tune holds.
        sig { void }
        def add_arpeggios
          previous = T.let(nil, T.nilable(Integer))
          (EIGHTH...@finish).step(EIGHTH) do |tick|
            next if placed(tick).any?

            held = @tune.reverse_each.find { |start, _| start <= tick }&.first || 0
            coming, coming_pitch = @tune.find { |start, _| start > tick } || [@finish, nil]
            next if coming - held < BEAT || tick == held

            # No echoes.
            steps = arpeggio_notes(tick) - [previous, coming_pitch]
            next if steps.empty?

            previous = T.must(steps[rung(tick, of: steps.size)])
            add_note(tick, stop: (tick / HALF + 1) * HALF, pitch: previous, price: ARPEGGIO_PRICE)
          end
        end

        # The first eighth takes the lowest note, and the next ones climb.
        sig { params(tick: Integer, of: Integer).returns(Integer) }
        def rung(tick, of:)
          # 1, 2 or 3 through the half measure
          place = tick % HALF / EIGHTH
          place == 1 ? 0 : [of - 1, place * of / EIGHTHS_IN_HALF].min
        end

        sig { params(tick: Integer).returns(T::Array[Integer]) }
        def arpeggio_notes(tick)
          sung = tune_over(tick)
          tones = chord(tick / HALF * HALF, span: HALF)
          lowest = [LOWEST_ARPEGGIO, ground_under(tick) + ROOM_ABOVE_BASS].max
          reach = sung <= LOW_TUNE ? (sung + ROOM_ABOVE_TUNE...LIGHT_CEILING) : (lowest...[
            sung - ROOM_BELOW_TUNE,
            ARPEGGIO_CEILING
          ].min)
          reach.select { |pitch|
            tones.include?(pitch % OCTAVE) &&
              !Theory::Semitones.semitone_apart?(sung, pitch)
          }
        end

        # The last bass note before a moment.
        sig { params(tick: Integer).returns(Integer) }
        def ground_under(tick)
          bass = @notes
            .select { |start, _, pitch| start <= tick - EIGHTH && pitch < GROUND_LIMIT }
            .max_by { |start, _, pitch| [start, -pitch] }
          bass ? bass.last : Guitar::LOW_E
        end
      end
    end
  end
end
