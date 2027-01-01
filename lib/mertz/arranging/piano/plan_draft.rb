# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Piano
      # A first plan for a piano score, to edit. It guesses which tracks belong to which
      # hand, picks a key with open strings in the bass, and starts a section wherever the
      # tempo changes. Which octave suits a phrase is left to the person.
      class PlanDraft
        extend T::Sig

        # Moments of one tempo and loudness. full says whether they are loud chords.
        class Stretch < T::Struct
          extend T::Sig

          const :ticks, T::Array[Integer]
          const :bpm, Float
          const :texture, String
          const :full, T::Boolean

          T::Sig::WithoutRuntime.sig { returns(Integer) }
          def start = T.must(ticks.first)

          T::Sig::WithoutRuntime.sig { params(other: Stretch).returns(T::Boolean) }
          def written_like?(other) = [texture, full] == [other.texture, other.full]

          T::Sig::WithoutRuntime.sig { params(other: Stretch).returns(T::Boolean) }
          def like?(other) = bpm == other.bpm && written_like?(other)
        end

        # A stretch and its octave.
        Placed = T.type_alias { [Stretch, Integer] }

        SHIFTS = T.let(-5..6, T::Range[Integer])

        # What a key is worth: for the keynote or its fifth on an open bass string, for the
        # keynote on the lowest one, and against each semitone the music has to move.
        OPEN_BASS = 5
        LOW_KEYNOTE = 8
        MOVED = 3
        FIFTH = 7

        # Notes at a moment, on average, that make a section chords.
        CHORDS = 2.5

        # The share of a stretch that is only a few of its notes.
        FEW = 0.1

        NOTES = 3
        NOTES_WHEN_LOUD = 4

        HEADER = <<~TEXT
          # How Mertz arranges this song. Change what you like and run it again. The same plan
          # always gives the same tab.
          #
          # tuning     standard, drop-d, or six pitches, such as D2,A2,D3,G3,B3,D4
          # transpose  semitones that everything moves by
          # pickup     quarter notes before the first full measure
          # right      the tracks of the right hand, counted from 0, and left those of the other
          # difficulty the hardest it may be, from 1 to 10, or playable for as much as hands can
          #            play. Leave it out for no limit.
          # highlights measures that may be harder, such as 45-52, because they matter most
          # sections   each lasts until the next one starts. from is measure.beat, so 12.1.5
          #            is measure 12, beat 1 and a half.
          #   texture  chords, arpeggio or toccata (the hands taking turns)
          #   octave   moves the tune, so change it only between phrases
          #   notes    the most notes in a chord
          #   full     true for loud chords that reach down to the open strings
          #   bpm      quarter notes per minute. Add bpm_at_end to speed up or slow down
          # bells      low chords to play as a single bass, such as [45.1, 46.1]
          # cues       such as {at: 14.1, dynamic: mf, words: Agitato}. hairpin is crescendo,
          #            diminuendo or stop
        TEXT

        # It picks the tuning and the semitones to move by, unless they are given.
        T::Sig::WithoutRuntime.sig do
          params(
            song: Songs::Midi::Song,
            title: String,
            difficulty: T.nilable(Difficulty),
            tuning: T.nilable(String),
            transpose: T.nilable(Integer)
          )
            .void
        end
        def initialize(song, title:, difficulty: nil, tuning: nil, transpose: nil)
          @difficulty = difficulty
          @song = song
          @title = title
          hands = Hands.new(song)
          @right = T.let(hands.right, T::Array[Integer])
          @left = T.let(hands.left, T::Array[Integer])
          tuning, transpose = best_setting(
            tunings: tuning ? [tuning] : Guitar::USUAL_TUNINGS,
            shifts: transpose ? [transpose] : SHIFTS.to_a
          )
          @tuning = T.let(tuning, String)
          @transpose = T.let(transpose, Integer)
          @by_phrase = T.let(false, T::Boolean)
        end

        # The plan as a file, with a note about each setting.
        T::Sig::WithoutRuntime.sig { returns(String) }
        def to_s = HEADER + yaml

        # The other draft, which may change the octave between any two phrases and not only where the tempo or the loudness
        # changes. Nil if that comes to the same.
        T::Sig::WithoutRuntime.sig { returns(T.nilable(String)) }
        def by_phrase
          @by_phrase = true
          other = to_s
          @by_phrase = false
          other unless other == to_s
        end

        # Whether a plan is this draft, or the one that Mertz 0.4 made of the song. Highlights only stand in a plan if somebody
        # asked for them, or for a ceiling.
        T::Sig::WithoutRuntime.sig { params(plan: Plan).returns(T::Boolean) }
        def like?(plan)
          plan.highlights.nil? && [to_s, by_phrase, earlier].compact.any? { |draft| alike?(plan, Plan.parse(draft)) }
        end

        private

        # In 0.4 each section was in the octave that suits it alone, down to its highest note, and the only cues were dynamics.
        T::Sig::WithoutRuntime.sig { returns(String) }
        def earlier
          yaml(
            parts: stretches.map { |stretch| [stretch, -octaves_over(frets_in(stretch.ticks))] },
            cues: cues.select { |cue| cue.key?("dynamic") }
          )
        end

        T::Sig::WithoutRuntime.sig {
          params(parts: T::Array[Placed], cues: T::Array[T::Hash[String, String]]).returns(String)
        }
        def yaml(parts: placed, cues: self.cues())
          fields = {
            "title" => @title,
            "tuning" => @tuning,
            "transpose" => @transpose,
            "difficulty" => @difficulty.is_a?(Symbol) ? @difficulty.to_s : @difficulty,
            "pickup" => @song.pickup.fdiv(BEAT),
            "right" => @right,
            "left" => @left,
            "sections" => sections(parts),
            "bells" => [],
            "cues" => cues
          }
          YAML.dump(fields.compact)
        end

        # The title and the difficulty don't change what is decided.
        T::Sig::WithoutRuntime.sig { params(one: Plan, other: Plan).returns(T::Boolean) }
        def alike?(one, other)
          said = [one, other].map { |plan|
            [
              plan.tuning,
              plan.transpose,
              plan.pickup,
              plan.right,
              plan.left,
              plan.bells,
              plan.cues,
              *plan.sections.map(&:serialize)
            ]
          }
          said.first == said.last
        end

        # The tuning and key that suit the bass best, without moving the music far.
        T::Sig::WithoutRuntime.sig {
          params(tunings: T::Array[String], shifts: T::Array[Integer]).returns([String, Integer])
        }
        def best_setting(tunings:, shifts:)
          tonic = Theory::Key.from_weights(weights).tonic_pc
          settings = tunings.product(shifts)
          T.must(
            settings.max_by { |tuning, shift|
              open_basses(tuning, tonic: tonic + shift) - MOVED * shift.abs
            }
          )
        end

        # What the open bass strings are worth in a key.
        T::Sig::WithoutRuntime.sig { params(tuning: String, tonic: Integer).returns(Integer) }
        def open_basses(tuning, tonic:)
          open = Guitar::Fretboard.parse_tuning(tuning).first(Guitar::BASS_STRINGS).map { |pitch| pitch % OCTAVE }
          wanted = [tonic % OCTAVE, (tonic + FIFTH) % OCTAVE]
          OPEN_BASS * (wanted & open).size + (open.first == wanted.first ? LOW_KEYNOTE : 0)
        end

        # How long each pitch class sounds.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Float]) }
        def weights
          totals = Array.new(OCTAVE, 0.0)
          @song.notes.each { |start, stop, pitch| totals[pitch % OCTAVE] += stop - start }
          totals
        end

        # A new section wherever the tempo or the octave changes, or chords get loud or quiet.
        T::Sig::WithoutRuntime.sig { params(parts: T::Array[Placed]).returns(T::Array[T::Hash[String, T.untyped]]) }
        def sections(parts)
          parts.map do |stretch, octave|
            {
              "from" => score.place_of(stretch.start),
              "texture" => stretch.texture,
              "octave" => octave,
              "notes" => stretch.full ? NOTES_WHEN_LOUD : NOTES,
              "full" => stretch.full,
              "bpm" => stretch.bpm.round
            }
          end
        end

        # Those of split, without a cut where nothing changes.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Stretch]) }
        def stretches
          @stretches ||= T.let(
            split.chunk_while { |one, other| one.like?(other) }.map { |same|
              T.must(same.first).with(ticks: same.flat_map(&:ticks))
            },
            T.nilable(T::Array[Stretch])
          )
        end

        # The stretches with an octave for each, cut where that changes. Grieg's Homesickness comes back an octave higher in
        # the middle of one, and that is no reason to have it low from the start.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Placed]) }
        def placed
          phrases
            .zip(octaves)
            .slice_when { |(one, low), (other, high)| low != high || !one.like?(other) }
            .map do |same|
              first, octave = same.fetch(0)
              [first.with(ticks: same.flat_map { |phrase, _| phrase.ticks }), octave]
            end
        end

        # The octave of each phrase. The tune isn't torn where only the tempo or the loudness changes.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
        def octaves
          parts = [nil, *phrases].zip(phrases).filter_map { |before, phrase|
            next unless phrase

            SteadyOctaves::Part.new(
              start: phrase.start,
              moments: phrase.ticks.count { |tick| score.right.key?(tick) },
              octave: octave(phrase.ticks),
              new_texture: !before&.written_like?(phrase)
            )
          }
          steady.call(parts)
        end

        # The stretches, or shorter ones that end where the tune breathes.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Stretch]) }
        def phrases
          return stretches unless @by_phrase

          @phrases ||= T.let(
            stretches.flat_map { |stretch|
              stretch.ticks.slice_before { |tick| steady.breaths.include?(tick) }.map { |ticks| stretch.with(ticks:) }
            },
            T.nilable(T::Array[Stretch])
          )
        end

        T::Sig::WithoutRuntime.sig { returns(SteadyOctaves) }
        def steady
          @steady ||= T.let(
            SteadyOctaves.new(@right.flat_map { |track| T.must(@song.snapped[track]) }, measures: score.measures),
            T.nilable(SteadyOctaves)
          )
        end

        T::Sig::WithoutRuntime.sig { returns(T::Array[Stretch]) }
        def split
          starts = [*@song.tempos.map { |tick, _| tick.round }, *dynamics.map(&:first)].uniq.sort
          pieces = score.ticks.slice_when { |one, other|
            starts.any? { |start| start > one && start <= other }
          }
          pieces.map do |ticks|
            first = ticks.first
            texture = texture(ticks)
            Stretch.new(ticks:, bpm: tempo_at(first), texture:, full: texture == "chords" && loud?(first))
          end
        end

        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(Float) }
        def tempo_at(tick)
          T.must(@song.tempos.reverse_each.find { |start, _| start.round <= tick }).last
        end

        T::Sig::WithoutRuntime.sig { returns(T::Array[Songs::Dynamics::Change]) }
        def dynamics = @song.dynamics_of(among: @right)

        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(T::Boolean) }
        def loud?(tick)
          name = dynamics.reverse_each.find { |start, _| start <= tick }&.last
          Songs::Dynamics::LOUD.include?(name)
        end

        # Some scores have a dynamic after the last note.
        T::Sig::WithoutRuntime.sig { returns(T::Array[T::Hash[String, String]]) }
        def cues
          marks = dynamics.map { |tick, name| [tick, "dynamic", name] }
          hairpins = @song.hairpins.map { |tick, name| [tick, "hairpin", name] }
          words = Songs::TempoWords.new(@song).call.map { |tick, said| [tick, "words", said] }
          inside = [*marks, *hairpins, *words].select { |tick, _, _| tick < score.finish }
          Common::Sorting.stable_sort_by(inside, &:first).map { |tick, kind, name|
            {"at" => score.place_of(tick), kind => name}
          }
        end

        T::Sig::WithoutRuntime.sig { returns(TwoHands) }
        def score = @score ||= T.let(
          TwoHands.new(@song, right: @right, left: @left),
          T.nilable(TwoHands)
        )

        T::Sig::WithoutRuntime.sig { params(ticks: T::Array[Integer]).returns(String) }
        def texture(ticks)
          struck = ticks.sum { |tick|
            score.right.fetch(tick, []).size + score.left.fetch(tick, []).size
          }
          struck >= CHORDS * ticks.size ? "chords" : "arpeggio"
        end

        # As written, or as far down as it takes to stay off the highest frets. But a few high notes don't send the tune down
        # two octaves, in among its basses, if there are frets for them after one.
        T::Sig::WithoutRuntime.sig { params(ticks: T::Array[Integer]).returns(Integer) }
        def octave(ticks)
          frets = frets_in(ticks)
          down = octaves_over(frets)
          down > 1 && few_over?(frets.map { |fret| fret - OCTAVE * (down - 1) }) ? 1 - down : -down
        end

        # Where the highest notes would lie on the highest string.
        T::Sig::WithoutRuntime.sig { params(ticks: T::Array[Integer]).returns(T::Array[Integer]) }
        def frets_in(ticks)
          open = T.must(Guitar::Fretboard.parse_tuning(@tuning).last)
          ticks.filter_map { |tick| score.right[tick]&.max }.map { |pitch| pitch + @transpose - open }
        end

        # How many octaves down all of them are easy.
        T::Sig::WithoutRuntime.sig { params(frets: T::Array[Integer]).returns(Integer) }
        def octaves_over(frets) = [((frets.max || 0) - Guitar::Hand::LAST_EASY_FRET).fdiv(OCTAVE).ceil, 0].max

        # Whether hardly any of these lie past the easy frets, and none past the last one.
        T::Sig::WithoutRuntime.sig { params(frets: T::Array[Integer]).returns(T::Boolean) }
        def few_over?(frets)
          over = frets.count { |fret| fret > Guitar::Hand::LAST_EASY_FRET }
          over <= FEW * frets.size && T.must(frets.max) <= Guitar::Hand::MAX_FRET
        end
      end
    end
  end
end
