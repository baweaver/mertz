# typed: strict
# frozen_string_literal: true

module Mertz
  module Teaching
    # Exercises for the hardest measures of a tab. Each one comes apart into what makes it hard:
    # its plucking on open strings, its worst change of chord, and then all of it, slowly.
    class Practice
      extend T::Sig

      # How many measures to practice.
      PLACES = 3

      # How fast to play them, as a share of the tempo.
      SLOWLY = 0.6

      # How often to play a measure, and from one chord to the other.
      TIMES = 2
      CHANGES = 4

      # What a teacher would put on one line. Ticks count from the start of the exercise.
      class Exercise < T::Struct
        const :words, String
        const :steps, T::Array[Guitar::Step]
        const :meter, [Integer, Integer]
        const :length, Integer
        const :count, Integer, default: 1
        const :bpm, Float
      end

      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).void }
      def initialize(tab)
        @tab = tab
        @played = T.let(
          tab.steps.group_by { |step| tab.measure_at(step.tick) },
          T::Hash[Songs::Measure, T::Array[Guitar::Step]]
        )
      end

      # The exercises as a tab of their own, the easiest place first.
      T::Sig::WithoutRuntime.sig { returns(Tabs::Tab) }
      def call
        exercises = hardest.reverse.flat_map { |measure|
          [plucking(measure), change(measure), slowly(measure)].compact
        }
        sheet(exercises).by(@tab.composer)
      end

      # The measures to practice, the hardest first. One that comes back only counts once.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Songs::Measure]) }
      def hardest
        different = @played.uniq { |measure, steps|
          steps.map { |step| [step.tick - measure.start, step.shape.places.sort] }
        }
        ranked = different.sort_by { |_, steps| -@tab.grade_of(steps).strain }
        ranked.first(PLACES).map(&:first)
      end

      private

      T::Sig::WithoutRuntime.sig { params(measure: Songs::Measure).returns(T.nilable(Exercise)) }
      def plucking(measure)
        steps = steps_in(measure).map { |step| open(step) }
        # A single string has no pattern.
        return if steps.flat_map { |step| step.shape.strings }.uniq.one?

        exercise("m. #{measure.number}, plucking", steps:, measure:)
      end

      T::Sig::WithoutRuntime.sig { params(measure: Songs::Measure).returns(Exercise) }
      def slowly(measure)
        exercise("m. #{measure.number}, slowly", steps: steps_in(measure), measure:)
      end

      T::Sig::WithoutRuntime.sig {
        params(words: String, steps: T::Array[Guitar::Step], measure: Songs::Measure).returns(Exercise)
      }
      def exercise(words, steps:, measure:)
        again = (0...TIMES).flat_map { |time| steps.map { |step| later(step, by: time * measure.length) } }
        bpm = SLOWLY * @tab.clock.bpm_at(measure.start)
        Exercise.new(words:, steps: again, meter: measure.meter, length: measure.length, count: TIMES, bpm:)
      end

      # The change of chord with the most fingers that have to jump, there and back.
      T::Sig::WithoutRuntime.sig { params(measure: Songs::Measure).returns(T.nilable(Exercise)) }
      def change(measure)
        steps = @played.fetch(measure)
        runs = Guitar::Patterns.grips([before(measure), *steps].compact)
        one, other = Common::Neighbors.in(runs).max_by { |left, right| jumps(left, right) }
        return if one.nil? || other.nil? || jumps(one, other).zero?

        chords = [chord(one), chord(other)].compact
        return unless chords.size == 2

        steps = (0...CHANGES).map { |count| later(T.must(chords[count % chords.size]), by: count * BEAT) }
        bpm = SLOWLY * @tab.clock.bpm_at(measure.start)
        Exercise.new(words: "m. #{measure.number}, chords", steps:, meter: [4, 4], length: BAR, bpm:)
      end

      # How many fingers jump from one run to the next.
      T::Sig::WithoutRuntime.sig {
        params(one: T::Array[Guitar::Step], other: T::Array[Guitar::Step]).returns(Integer)
      }
      def jumps(one, other) = Guitar::ChordChanges.jumps(
        Guitar::ChordChanges.grip(one),
        Guitar::ChordChanges.grip(other)
      )

      # The last moment before a measure.
      T::Sig::WithoutRuntime.sig { params(measure: Songs::Measure).returns(T.nilable(Guitar::Step)) }
      def before(measure) = @tab.steps.take_while { |step| step.tick < measure.start }.last

      # Everything a grip covers, as one chord that lasts a beat.
      T::Sig::WithoutRuntime.sig { params(run: T::Array[Guitar::Step]).returns(T.nilable(Guitar::Step)) }
      def chord(run)
        places = run.flat_map { |step| step.shape.places }.uniq { |place| place[1] }.sort
        shape = Guitar::Hand.yardstick.finger(places) or return
        Guitar::Step.new(tick: 0, ends: shape.pitches.to_h { |pitch| [pitch, BEAT] }, shape:, cost: shape.cost)
      end

      # A measure's steps, counted from its start. Nothing rings on past its end.
      T::Sig::WithoutRuntime.sig { params(measure: Songs::Measure).returns(T::Array[Guitar::Step]) }
      def steps_in(measure)
        @played.fetch(measure).map do |step|
          ends = step.ends.transform_values { |stop| [stop, measure.stop].min - measure.start }
          Guitar::Step.new(tick: step.tick - measure.start, ends:, shape: step.shape, cost: step.cost)
        end
      end

      # The same strings with nothing fretted.
      T::Sig::WithoutRuntime.sig { params(step: Guitar::Step).returns(Guitar::Step) }
      def open(step)
        places = step.shape.places.map { |_, string, _| [T.must(@tab.tuning[string]), string, 0] }
        shape = T.must(Guitar::Hand.yardstick.finger(places))
        stop = T.must(step.ends.values.max)
        Guitar::Step.new(tick: step.tick, ends: shape.pitches.to_h { |pitch| [pitch, stop] }, shape:, cost: 0.0)
      end

      T::Sig::WithoutRuntime.sig { params(step: Guitar::Step, by: Integer).returns(Guitar::Step) }
      def later(step, by:)
        ends = step.ends.transform_values { |stop| stop + by }
        Guitar::Step.new(tick: step.tick + by, ends:, shape: step.shape, cost: step.cost)
      end

      # One exercise after the other.
      T::Sig::WithoutRuntime.sig { params(exercises: T::Array[Exercise]).returns(Tabs::Tab) }
      def sheet(exercises)
        start = 0
        placed = exercises.map { |one| [one, start].tap { start += one.length * one.count } }
        steps = placed.flat_map { |one, from| one.steps.map { |step| later(step, by: from) } }
        cues = placed.map { |one, from| Tabs::Cue.new(tick: from, words: one.words) }
        Tabs::Tab.new(
          title: "#{@tab.title}: practice",
          result: result(steps),
          measures: measures(placed),
          clock: Songs::Clock.new(placed.map { |one, from| [from, one.bpm] }),
          key: @tab.key,
          grids: grids(steps),
          markings: Tabs::Markings.new(cues:, tremolo: @tab.markings.tremolo),
          note_count: steps.sum { |step| step.shape.places.size },
          corrected: 0
        )
      end

      # The grid that the notes of each beat are on.
      T::Sig::WithoutRuntime.sig { params(steps: T::Array[Guitar::Step]).returns(Songs::Grids) }
      def grids(steps)
        found = steps.map(&:tick).group_by { |tick| tick / BEAT }.transform_values do |ticks|
          ticks.all? { |tick| (tick % Songs::Midi::BINARY_GRID).zero? } ? Songs::Midi::BINARY_GRID : Songs::Midi::TRIPLET_GRID
        end

        Songs::Grids.new(found:)
      end

      T::Sig::WithoutRuntime.sig { params(steps: T::Array[Guitar::Step]).returns(Guitar::Solver::Result) }
      def result(steps)
        was = @tab.result
        Guitar::Solver::Result.new(
          tuning: was.tuning,
          capo: was.capo,
          transpose: was.transpose,
          steps:,
          dropped: [],
          moved: 0,
          octaved: {},
          score: 0.0
        )
      end

      T::Sig::WithoutRuntime.sig { params(placed: T::Array[[Exercise, Integer]]).returns(T::Array[Songs::Measure]) }
      def measures(placed)
        all = placed.flat_map { |one, start|
          (0...one.count).map { |time| [start + time * one.length, one.length, *one.meter] }
        }
        all.each_with_index.map { |(start, length, beats, beat_type), index|
          Songs::Measure.new(number: index + 1, start:, stop: start + length, beats:, beat_type:)
        }
      end
    end
  end
end
