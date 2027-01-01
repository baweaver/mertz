# typed: strict
# frozen_string_literal: true

module Mertz
  module Teaching
    module Insights
      # Finds the moments of a tab that need a technique.
      class Techniques
        extend T::Sig

        # Strings under one finger that make a barre a full one.
        FULL_BARRE = 5

        # How many frets the hand moves in a shift that needs practice, and how many a stretch
        # covers.
        SHIFT = 3
        STRETCH = 4

        # The least moments under one grip, and strings, that make an arpeggio.
        ARPEGGIO = 4
        ARPEGGIO_STRINGS = 3

        # What a change of chord costs when several fingers have to jump, and quickly.
        HARD_CHANGE = 4.0

        # Thumb notes in a row, on different pitches, that make a line of their own.
        WALK = 4

        # In semitones. A bass that leaps further than this isn't walking.
        FOURTH = 5

        # Notes in a chord that four fingers can't pluck without a thumb that sweeps.
        BIG_CHORD = 5

        # The frets past the neck joint.
        HIGH = 12

        # Moments a second that make a passage quick, and over how many moments.
        QUICK = 6.0
        PASSAGE = 6

        # Seconds that a note of the tune lasts when something moves below it.
        SINGING = 0.6

        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).void }
        def initialize(tab)
          @tab = tab
          @steps = T.let(tab.steps, T::Array[Guitar::Step])
          @clock = T.let(tab.clock, Songs::Clock)
        end

        # Technique => the ticks where it is needed.
        T::Sig::WithoutRuntime.sig { returns(T::Hash[Symbol, T::Array[Integer]]) }
        def call
          {**fretting, **plucking}.reject { |_, places| places.empty? }
        end

        # The runs of moments that one grip covers, note by note.
        T::Sig::WithoutRuntime.sig { returns(T::Array[T::Array[Guitar::Step]]) }
        def arpeggios
          @arpeggios ||= T.let(
            Guitar::Patterns.grips(@steps).select { |run|
              singles = run.count { |step| step.shape.places.one? }
              run.size >= ARPEGGIO &&
                2 *
                singles > run.size &&
                run.flat_map { |step| step.shape.strings }.uniq.size >= ARPEGGIO_STRINGS
            },
            T.nilable(T::Array[T::Array[Guitar::Step]])
          )
        end

        # The plucking that comes back most in the arpeggios, such as "p i m a".
        T::Sig::WithoutRuntime.sig { returns(T.nilable(String)) }
        def pattern
          played = arpeggios.map { |run| run.map { |step| fingers(step) } }
          groups = played.flat_map { |run| run.slice_before { |letters| letters.include?("p") }.to_a }
          groups.select { |group| group.size > 1 }.tally.max_by(&:last)&.first&.join(" ")
        end

        private

        # What the left hand has to do.
        T::Sig::WithoutRuntime.sig { returns(T::Hash[Symbol, T::Array[Integer]]) }
        def fretting
          {
            full_barre: ticks { |step| step.shape.barre >= FULL_BARRE },
            half_barre: ticks { |step| step.shape.barre.positive? && step.shape.barre < FULL_BARRE },
            stretch: ticks { |step| stretched?(step) },
            shift: shifts,
            chord_change: chord_changes,
            harmonics: @tab.markings.harmonics.map(&:first).uniq,
            high: ticks { |step| (step.shape.highest || 0) > HIGH }
          }
        end

        # What the right hand has to do.
        T::Sig::WithoutRuntime.sig { returns(T::Hash[Symbol, T::Array[Integer]]) }
        def plucking
          {
            arpeggio: arpeggios.flatten.map(&:tick),
            scale: Guitar::Patterns.scales(@steps).map(&:tick),
            tremolo: Guitar::Patterns.tremolo(@steps, clock: @clock).flatten.map(&:tick),
            walking_bass: walks.flatten,
            singing:,
            big_chord: ticks { |step| step.shape.places.size >= BIG_CHORD },
            quick:
          }
        end

        T::Sig::WithoutRuntime.sig {
          params(block: T.proc.params(step: Guitar::Step).returns(T::Boolean)).returns(T::Array[Integer])
        }
        def ticks(&block) = @steps.select(&block).map(&:tick)

        T::Sig::WithoutRuntime.sig { params(step: Guitar::Step).returns(String) }
        def fingers(step)
          pluck = @tab.plucks[step.tick] or return ""
          step.shape.strings.sort.map { |string| pluck.finger(string) }.join
        end

        T::Sig::WithoutRuntime.sig { params(step: Guitar::Step).returns(T::Boolean) }
        def stretched?(step)
          low, high = step.shape.lowest, step.shape.highest
          !low.nil? && !high.nil? && high - low >= STRETCH
        end

        # Where the hand lands after a move up or down the neck.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
        def shifts
          hand = T.let(nil, T.nilable(Integer))
          @steps.filter_map do |step|
            before = hand
            hand, = Guitar::Hand.yardstick.move(hand, shape: step.shape)
            step.tick if before && hand && (hand - before).abs >= SHIFT
          end
        end

        T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
        def chord_changes
          costs = Guitar::ChordChanges.costs(@steps, clock: @clock)
          @steps.zip(costs).filter_map { |step, cost| step.tick if T.must(cost) >= HARD_CHANGE }
        end

        # Bass notes that the thumb plays one after the other and that go somewhere.
        T::Sig::WithoutRuntime.sig { returns(T::Array[T::Array[Integer]]) }
        def walks
          bass = @steps.filter_map { |step|
            low = T.must(step.shape.places.min)
            [step.tick, low.first] if fingers(step).start_with?("p") && low[1] < Guitar::Plucking::THUMB_STRING
          }
          moving = bass.slice_when { |one, other|
            one.last == other.last || (one.last - other.last).abs > FOURTH || other.first - one.first > BEAT
          }
          moving.select { |run| run.size >= WALK }.map { |run| run.map(&:first) }
        end

        # Where something moves while a note of the tune goes on sounding.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
        def singing
          held = T.let(nil, T.nilable([Integer, Integer]))
          @steps.filter_map do |step|
            sung = @tab.markings.lead[step.tick]
            if sung && step.ends.key?(sung)
              held = [step.tick, step.ends.fetch(sung)]
              next
            end

            step.tick if held && step.tick < held.last && seconds(held.first, held.last) >= SINGING
          end
        end

        T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
        def quick
          @steps
            .each_cons(PASSAGE)
            .select { |some|
              (PASSAGE - 1) / seconds(T.must(some.first).tick, T.must(some.last).tick) >= QUICK
            }
            .flatten
            .map(&:tick)
            .uniq
        end

        T::Sig::WithoutRuntime.sig { params(from: Integer, to: Integer).returns(Float) }
        def seconds(from, to) = [@clock.seconds_at(to) - @clock.seconds_at(from), 0.001].max
      end
    end
  end
end
