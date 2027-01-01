# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Piano
      # A piano score and a plan in, a guitar solo out.
      #
      #   Plan        the decisions a person makes, read from a file
      #   PlanDraft   a first plan for a score, to edit
      #   TwoHands    what each hand strikes
      #   Voicer      the ways to play each moment
      #   EasiestWay  picks among them
      class Arranger
        extend T::Sig

        T::Sig::WithoutRuntime.sig { params(song: Songs::Midi::Song, plan: Plan, title: String).void }
        def initialize(song, plan:, title:)
          @song = T.let(song.with_pickup(plan.pickup), Songs::Midi::Song)
          @plan = plan
          @title = T.let(plan.title || title, String)
          @score = T.let(
            TwoHands.new(@song, right: plan.right, left: plan.left),
            TwoHands
          )
          @tuning = T.let(Guitar::Fretboard.parse_tuning(plan.tuning), T::Array[Integer])
          @starts = T.let(section_starts, T::Array[[Integer, Section]])
        end

        T::Sig::WithoutRuntime.sig { returns(Tabs::Tab) }
        def call
          moments = @score.ticks.map { |tick| moment_at(tick) }
          clock = Songs::Clock.new(tempos)
          shapes = shapes_for(moments, clock:)
          notes = sounding(moments, shapes:)
          Converter
            .new(song_of(notes), title: @title, octaves: false)
            .tab(
              tuning: @plan.tuning,
              constraints: constraints(moments, shapes:, notes:),
              markings: Tabs::Markings.new(lead: tune(moments), cues:)
            )
            .transposed(by: @plan.transpose)
        end

        private

        # The chosen notes at the tempo of the plan.
        T::Sig::WithoutRuntime.sig { params(notes: T::Array[Span]).returns(Songs::Midi::Song) }
        def song_of(notes)
          Songs::Midi::Song.new(
            tracks: [notes],
            tempos:,
            meters: @song.meters,
            pickup: @song.pickup,
            origin: @song.origin,
            keys: [key]
          )
        end

        T::Sig::WithoutRuntime.sig {
          params(moments: T::Array[Moment], clock: Songs::Clock).returns(T::Array[Guitar::Hand::Shape])
        }
        def shapes_for(moments, clock:)
          EasiestWay.new(tuning: @tuning, clock:).shapes(moments)
        rescue Stuck => e
          raise(
            Error,
            "no hand can hold what the plan asks for at #{@score.place_of(e.tick)}. " \
              "Try another octave there, or a new section."
          )
        end

        T::Sig::WithoutRuntime.sig { returns(T::Array[[Integer, Section]]) }
        def section_starts
          starts = @plan.sections.map { |section| [@score.tick_at(section.from), section] }
          first = starts.first or raise(Error, "the plan has no sections")
          raise Error, "the sections aren't in order" if starts != starts.sort_by(&:first)
          if first.first > T.must(@score.ticks.first)
            raise Error, "the first section starts after the music"
          end

          starts
        end

        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(Moment) }
        def moment_at(tick)
          _, section = T.must(@starts.reverse_each.find { |start, _| start <= tick })
          Voicer.new(tuning: @tuning, transpose: @plan.transpose).moment(
            tick,
            above: @score.right.fetch(tick, []),
            below: @score.left.fetch(tick, []),
            section:,
            on_beat: @score.on_beat?(tick),
            bell: bells.include?(tick)
          )
        end

        T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
        def bells
          @bells ||= T.let(
            @plan.bells.map { |place| @score.tick_at(place) },
            T.nilable(T::Array[Integer])
          )
        end

        T::Sig::WithoutRuntime.sig { returns(T::Array[[Float, Float]]) }
        def tempos
          @starts
            .each_with_index
            .flat_map { |(start, section), index| speeds(section, start:, stop: stop_of(index)) }
            .map { |tick, bpm| [tick.to_f, bpm] }
            .chunk_while { |one, other|
              one.last == other.last
            }
            .map { |same| T.must(same.first) }
        end

        # Where a section ends.
        T::Sig::WithoutRuntime.sig { params(index: Integer).returns(Integer) }
        def stop_of(index) = @starts[index + 1]&.first || T.must(@score.ticks.last)

        T::Sig::WithoutRuntime.sig do
          params(section: Section, start: Integer, stop: Integer)
            .returns(T::Array[Songs::Tempos::Change])
        end
        def speeds(section, start:, stop:)
          goal = section.bpm_at_end
          return [[start, section.bpm]] unless goal

          steps = Songs::Tempos.gradual(start:, stop:, from: section.bpm, to: goal)
          steps.reject { |tick, _| tick >= stop }
        end

        T::Sig::WithoutRuntime.sig { returns([Float, Integer]) }
        def key
          fifths = T.must(@song.keys.first).last
          [0.0, Theory::Semitones.transposed_key(fifths, by: @plan.transpose)]
        end

        T::Sig::WithoutRuntime.sig { returns(T::Array[Tabs::Cue]) }
        def cues
          written = @plan.cues.map { |cue|
            Tabs::Cue.new(
              tick: @score.tick_at(cue.fetch("at")),
              dynamic: cue["dynamic"],
              words: cue["words"],
              hairpin: cue["hairpin"]
            )
          }
          Common::Sorting.stable_sort_by([*written, *gradual_changes], &:tick)
        end

        # The words for sections that speed up or slow down.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Tabs::Cue]) }
        def gradual_changes
          @starts.filter_map do |start, section|
            goal = section.bpm_at_end
            Tabs::Cue.new(tick: start, words: goal > section.bpm ? "accel." : "rit.") if goal
          end
        end

        # Tick => pitch.
        T::Sig::WithoutRuntime.sig { params(moments: T::Array[Moment]).returns(T::Hash[Integer, Integer]) }
        def tune(moments) = moments.to_h { |moment| [moment.tick, moment.tune] }.compact

        # The chosen notes, with how long each one sounds.
        T::Sig::WithoutRuntime.sig do
          params(moments: T::Array[Moment], shapes: T::Array[Guitar::Hand::Shape])
            .returns(T::Array[Span])
        end
        def sounding(moments, shapes:)
          strokes = moments.select(&:bell).map(&:tick)
          following = moments.drop(1).map(&:tick) << @score.finish
          moments.zip(shapes, following).flat_map do |moment, shape, after|
            T.must(shape).pitches.map do |pitch|
              stop = if pitch == moment.bell
                bell_stops(moment.tick, strokes:)
              else
                note_stops(moment, following: T.must(after))
              end

              [moment.tick, stop, pitch]
            end
          end
        end

        # A bell rings until the next one, for a measure at most.
        T::Sig::WithoutRuntime.sig { params(tick: Integer, strokes: T::Array[Integer]).returns(Integer) }
        def bell_stops(tick, strokes:)
          [strokes.find { |stroke| stroke > tick } || @score.finish, tick + BAR].min
        end

        # An arpeggio rings together until the beat is over.
        T::Sig::WithoutRuntime.sig { params(moment: Moment, following: Integer).returns(Integer) }
        def note_stops(moment, following:)
          return following unless moment.section.texture == "arpeggio"

          [@score.beat_after(moment.tick), following].max
        end

        # Holds the solver to the voicings and shapes that were chosen.
        T::Sig::WithoutRuntime.sig do
          params(
            moments: T::Array[Moment],
            shapes: T::Array[Guitar::Hand::Shape],
            notes: T::Array[Span]
          )
            .returns(Guitar::Constraints)
        end
        def constraints(moments, shapes:, notes:)
          exact = moments.zip(shapes).to_h do |moment, shape|
            [moment.tick, T.must(shape).places.map { |_, string, fret| [string, fret] }]
          end

          held = notes.map { |start, _, pitch| [start, pitch] }
          Guitar::Constraints.new(held: held.to_set, tune: tune(moments).to_a.to_set, exact:)
        end
      end
    end
  end
end
