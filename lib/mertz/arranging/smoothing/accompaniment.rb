# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    class Smoothing
      # Chooses what accompanies each measure: what was heard, or one of a few figures over the
      # chord that was heard. A figure costs what it changes, and earns what it does for the
      # music, by the weights of Musicality. The cheapest way through all the measures wins, so a
      # figure stays until the music really changes.
      class Accompaniment
        extend T::Sig

        # What it costs to leave out or add everything, with no freedom.
        LEFT_OUT = 3.0
        ADDED = 3.0

        # Some of that is left with all of it, so that the song is still the song.
        ALWAYS = 0.12

        # What it costs to be twice as busy as the song is there, or half as busy.
        BUSIER = 0.4

        # What it costs that a measure starts without a bass. Written arrangements have one in four
        # measures of five.
        BARE = 0.7

        # What it costs to lose the inner voices of a demanding piece, however free it is.
        LINES_LOST = 1.0

        # A bass is lower than this.
        BASS_BELOW = 52

        # The names in a chord, and how much each has to sound next to the strongest. A low note
        # says more about it.
        NAMES = 4
        WEAKEST = 0.3
        LOW = 2.0

        # Notes whose pitch the voices choose.
        FREE = -1
        FREE_BASS = -2
        FREE_SECOND = -3

        # In ticks: how near a note that was heard has to be to be played in a place.
        NEAR = T.let(BEAT / 4, Integer)

        # In ticks: how soon the same note may come again.
        AGAIN = T.let(EIGHTH, Integer)

        # Semitones that rub, within an octave.
        RUBS = T.let([1, 11].freeze, T::Array[Integer])

        # Freedom from which the chords are thinned, and notes ring.
        THINNED = 0.3

        # The notes of a measure, and every place in it where something starts, the tune too.
        class Choice < T::Struct
          const :notes, Spans
          const :places, T::Array[Integer]
          const :cost, Float
        end

        Way = T.type_alias { [Float, T::Array[Choice]] }

        sig {
          params(
            notes: Spans,
            tune: Spans,
            measures: T::Array[Measure],
            freedom: Float,
            character: Character,
            lines: T::Array[Spans],
            heard: Spans
          )
            .void
        }
        def initialize(notes, tune:, measures:, freedom:, character:, lines:, heard:)
          @notes = notes
          @heard = heard
          @tune = tune
          @measures = measures
          @freedom = freedom
          @manner = T.let(character.manner, Character::Manner)
          @climax = T.let(character.climax, T::Range[Integer])
          @full = T.let(lines.any?, T::Boolean)
          @lines = T.let(lines.flatten(1).to_set, T::Set[Span])
          @most = T.let(@manner.most + lines.size, Integer)
        end

        sig { returns(Spans) }
        def call
          voices = VoiceLeading.new(@tune)
          chosen = @measures.zip(best_way).flat_map { |measure, choice| led(T.must(choice).notes, measure:, voices:) }
          few = Figures.new(chosen.sort, tune: @tune, heard: @heard, measures: @measures, freedom: @freedom).call
          ringing(steady(clear(few.sort)))
        end

        private

        # The notes that were chosen, with the free ones where their voice leads.
        sig { params(notes: Spans, measure: Measure, voices: VoiceLeading).returns(Spans) }
        def led(notes, measure:, voices:)
          chord = chord_in(measure)
          # The first voice comes before the second, which goes under it.
          notes.sort_by { |start, _, pitch| [start, pitch == FREE_SECOND ? 1 : 0, pitch] }.map do |start, stop, pitch|
            tick = start + measure.start
            [
              tick,
              stop + measure.start,
              pitch.negative? ? free_note(pitch, tick:, chord:, voices:) : heard_note(pitch, tick:, voices:)
            ]
          end
        end

        sig { params(kind: Integer, tick: Integer, chord: T::Array[Integer], voices: VoiceLeading).returns(Integer) }
        def free_note(kind, tick:, chord:, voices:)
          case kind
          when FREE_BASS
            voices.bass(tick, chord:)
          when FREE_SECOND
            voices.second(chord:)
          else
            voices.middle(tick, chord:)
          end
        end

        # The voices go on from what was heard.
        sig { params(pitch: Integer, tick: Integer, voices: VoiceLeading).returns(Integer) }
        def heard_note(pitch, tick:, voices:)
          pitch < BASS_BELOW ? voices.heard_bass(tick, pitch) : voices.heard_middle(pitch)
          pitch
        end

        sig { returns(T::Array[Choice]) }
        def best_way
          ways = T.let([[0.0, []]], T::Array[Way])
          @measures.each do |measure|
            ways = choices_for(measure).map { |choice|
              total, before = T.must(ways.min_by { |sum, line| sum + change(line.last, choice) })
              [total + change(before.last, choice) + choice.cost, [*before, choice]]
            }
          end

          T.must(ways.min_by(&:first)).last
        end

        # What it costs that a measure is unlike the one before.
        sig { params(before: T.nilable(Choice), choice: Choice).returns(Float) }
        def change(before, choice)
          return 0.0 if before.nil? || (before.places.empty? && choice.places.empty?)

          both = (before.places & choice.places).size.fdiv((before.places | choice.places).size)
          weight(:like_before) * @freedom * (1 - both)
        end

        sig { params(question: Symbol).returns(Float) }
        def weight(question) = Musicality.scales.fetch(question).first

        sig { params(measure: Measure).returns(T::Array[Choice]) }
        def choices_for(measure)
          heard = inside(@notes, measure)
          sung = inside(@tune, measure)
          return [choice([], heard:, sung:, measure:)] if heard.empty? && sung.empty?

          chord = chord_in(measure)
          figures = chord.empty? ? [] : steps_in(measure).map { |step| figure(measure, chord:, heard:, sung:, step:) }
          with_bass = chord.empty? ? [] : [
            grounded(thinned(heard, measure:), chord:, length: measure.stop - measure.start)
          ]
          [thinned(heard, measure:), *with_bass, *figures].map { |notes| choice(notes, heard:, sung:, measure:) }
        end

        # A demanding piece may move in eighths too, whatever its character. How busy the song is
        # decides between them.
        sig { returns(T::Array[Integer]) }
        def steps = @full ? [*@manner.figures, EIGHTH].uniq : @manner.figures

        # A figure in beats goes by the beats of the measure, which are dotted in 6/8.
        sig { params(measure: Measure).returns(T::Array[Integer]) }
        def steps_in(measure)
          steps.map { |step| (step % BEAT).zero? ? step / BEAT * measure.beat : step }
        end

        # In ticks from the start of the measure.
        sig { params(line: Spans, measure: Measure).returns(Spans) }
        def inside(line, measure)
          line.select { |start, _, _| measure.include?(start) }.map { |start, stop, pitch|
            [start - measure.start, stop - measure.start, pitch]
          }
        end

        sig { params(notes: Spans, heard: Spans, sung: Spans, measure: Measure).returns(Choice) }
        def choice(notes, heard:, sung:, measure:)
          places = [*notes, *sung].map(&:first).uniq.sort
          Choice.new(
            notes:,
            places:,
            cost: unfaithful(notes, heard:) +
              unmusical(places, measure:) +
              busier(notes, heard:) +
              bare(notes) +
              lines_lost(notes, heard:, measure:)
          )
        end

        # The share of what was heard that is missing, and the share that nobody heard.
        sig { params(notes: Spans, heard: Spans).returns(Float) }
        def unfaithful(notes, heard:)
          mine, theirs = [notes, heard].map { |spans| spans.map { |start, _, pitch| [start, pitch % OCTAVE] } }
          missing = T.must(theirs).empty? ? 0.0 : (T.must(theirs) - T.must(mine)).size.fdiv(T.must(theirs).size)
          added = T.must(mine).empty? ? 0.0 : (T.must(mine) - T.must(theirs)).size.fdiv(T.must(mine).size)
          (LEFT_OUT * missing + ADDED * added) * [1 - @freedom, ALWAYS].max
        end

        # Beats with nothing on them, and gaps that lurch.
        sig { params(places: T::Array[Integer], measure: Measure).returns(Float) }
        def unmusical(places, measure:)
          beats = measure.beat_places
          empty = (beats - places).size.fdiv(beats.size)
          gaps = [*places, measure.stop - measure.start].each_cons(2).map { |one, other|
            [T.must(other) - T.must(one), 1].max
          }
          uneven = gaps.each_cons(2).sum(0.0) { |one, other| Math.log2(T.must(other).fdiv(T.must(one))).abs } /
            [gaps.size - 1, 1].max
          @freedom * (weight(:every_beat) * empty + weight(:even) * [uneven, 1.0].min)
        end

        sig { params(notes: Spans).returns(Float) }
        def bare(notes)
          notes.any? { |start, _, pitch| start < BEAT && pitch < BASS_BELOW } ? 0.0 : BARE * @freedom
        end

        # The song decides how much goes on, so that a quiet part stays quiet.
        sig { params(notes: Spans, heard: Spans).returns(Float) }
        def busier(notes, heard:)
          mine, theirs = [notes, heard].map { |spans| spans.map(&:first).uniq.size + 1 }
          BUSIER * Math.log2(T.must(mine).fdiv(T.must(theirs))).abs
        end

        # The lowest note of each moment, and those above it that belong to an inner voice or last the
        # longest: more of them in a demanding piece, and in its climax.
        sig { params(notes: Spans, measure: Measure).returns(Spans) }
        def thinned(notes, measure:)
          return notes if @freedom < THINNED

          most = @most + (@climax.cover?(measure.start) ? 1 : 0)
          notes.group_by(&:first).values.flat_map do |together|
            low, *rest = together.uniq(&:last).sort_by(&:last)
            [T.must(low), *rest.max_by(most - 1) { |note| [in_line?(note, measure:) ? 1 : 0, note[1] - note.first] }]
          end
        end

        sig { params(note: Span, measure: Measure).returns(T::Boolean) }
        def in_line?(note, measure:)
          start, stop, pitch = note
          @lines.include?([start + measure.start, stop + measure.start, pitch])
        end

        # The share of the inner voices that is missing.
        sig { params(notes: Spans, heard: Spans, measure: Measure).returns(Float) }
        def lines_lost(notes, heard:, measure:)
          line = heard.select { |note| in_line?(note, measure:) }
          return 0.0 if line.empty?

          lost = line.reject { |start, _, pitch|
            notes.any? { |from, _, other| other == pitch && (from - start).abs <= NEAR }
          }
          LINES_LOST * lost.size / line.size
        end

        # The names that sound in a measure, the strongest first.
        sig { params(measure: Measure).returns(T::Array[Integer]) }
        def chord_in(measure)
          weights = Hash.new(0.0)
          [*@notes, *@tune].each do |start, stop, pitch|
            long = [stop, measure.stop].min - [start, measure.start].max
            weights[pitch % OCTAVE] += (pitch < BASS_BELOW ? LOW : 1.0) * long if long.positive?
          end

          strongest = weights.values.max or return []
          weights.select { |_, one| one >= WEAKEST * strongest }.max_by(NAMES, &:last).map(&:first)
        end

        # A bass, and then chord notes at every step. Where a note was heard, it is that one.
        sig do
          params(measure: Measure, chord: T::Array[Integer], heard: Spans, sung: Spans, step: Integer)
            .returns(Spans)
        end
        def figure(measure, chord:, heard:, sung:, step:)
          length = measure.stop - measure.start
          (0...length).step(step).each_with_index.flat_map do |place, index|
            near = thinned(heard.select { |start, _, _| (start - place).abs <= NEAR }, measure:).uniq { |_, _, pitch|
              pitch % OCTAVE
            }
            near = near.map { |_, stop, pitch| [place, [stop, place + step].max, pitch] }
            if index.zero?
              next [bass(near, chord:, length:), *near.reject { |_, _, pitch| pitch < BASS_BELOW }.first(1)]
            end

            near.empty? ? free_at(place, length:, beat: measure.beat) : near
          end
        end

        # What was heard, over a bass where the measure starts.
        sig { params(heard: Spans, chord: T::Array[Integer], length: Integer).returns(Spans) }
        def grounded(heard, chord:, length:)
          near = heard.select { |start, _, _| start.zero? }
          [bass(near, chord:, length:), *heard].uniq { |start, _, pitch| [start, pitch] }
        end

        # One free note, or two on the beats of a demanding piece.
        sig { params(place: Integer, length: Integer, beat: Integer).returns(Spans) }
        def free_at(place, length:, beat:)
          both = @full && (place % beat).zero?
          [[place, length, FREE], *([[place, length, FREE_SECOND]] if both)]
        end

        # The lowest note that was heard there, or the root.
        sig { params(near: Spans, chord: T::Array[Integer], length: Integer).returns(Span) }
        def bass(near, chord:, length:)
          low = near.map(&:last).select { |pitch| pitch < BASS_BELOW }.min
          [0, length, low || FREE_BASS]
        end

        # Without notes that rub against the tune.
        sig { params(notes: Spans).returns(Spans) }
        def clear(notes)
          return notes if @freedom < THINNED

          notes.reject do |start, _, pitch|
            index = (@tune.bsearch_index { |sung, _, _| sung > start } || @tune.size) - 1
            _, stop, sung = @tune[index] if index >= 0
            sung && T.must(stop) > start && RUBS.include?((sung - pitch).abs % OCTAVE)
          end
        end

        # Without notes that come again before the last one could be heard. On a guitar that is a stutter.
        sig { params(notes: Spans).returns(Spans) }
        def steady(notes)
          return notes if @freedom < THINNED

          sung = @tune.group_by(&:last).transform_values { |same| same.map(&:first) }
          last = T.let({}, T::Hash[Integer, Integer])
          notes.select do |start, _, pitch|
            before = last[pitch]
            again = before && start - before < AGAIN
            last[pitch] = start unless again
            !again && sung.fetch(pitch, []).none? { |other| (other - start).abs < AGAIN }
          end
        end

        # Every note rings until its measure is over, or something next to it is played.
        sig { params(notes: Spans).returns(Spans) }
        def ringing(notes)
          return notes if @freedom < THINNED

          all = [*notes, *@tune].sort
          notes.map do |start, stop, pitch|
            limit = [@measures.find { |one| one.include?(start) }&.stop || stop, stop].max
            [start, [first_rub(all, pitch, from: start, to: limit) || limit, start + NEAR].max, pitch]
          end
        end

        # When a note comes that is a semitone or a tone away, in any octave for a semitone.
        sig { params(all: Spans, pitch: Integer, from: Integer, to: Integer).returns(T.nilable(Integer)) }
        def first_rub(all, pitch, from:, to:)
          later = all.bsearch_index { |start, _, _| start > from } || all.size
          T.must(all[later..]).each do |start, _, other|
            return if start >= to
            return start if (other - pitch).abs <= 2 || RUBS.include?((other - pitch).abs % OCTAVE)
          end

          nil
        end
      end
    end
  end
end
