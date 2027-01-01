# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Finishing
      # Plays slow, high notes as harmonics, which ring like a bell and don't need the hand to
      # go as far up the neck.
      class Harmonics
        extend T::Sig

        # Where to touch an open string, and how many semitones above it that sounds.
        NATURAL = T.let({12 => 12, 7 => 19, 5 => 24}.freeze, T::Hash[Integer, Integer])

        # An artificial one sounds an octave above the fret that is held. The plucking hand
        # touches the string twelve frets higher.
        ARTIFICIAL = OCTAVE

        # Seconds that a note must last to be worth it. An artificial one takes longer to set up.
        LONG = 0.5
        LONGER = 1.0

        # The lowest fret that a harmonic takes the place of.
        HIGH = 8

        # Whether a harmonic is an artificial one, for the open string it is on. On the seventh
        # fret both kinds sound the same, and the natural one is easier.
        T::Sig::WithoutRuntime.sig { params(place: Guitar::Place, open: Integer).returns(T::Boolean) }
        def self.artificial?(place, open:) = NATURAL[place[2]] != place[0] - open

        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).void }
        def initialize(tab)
          @tab = tab
          @tuning = T.let(tab.tuning, T::Array[Integer])
        end

        # The same tab if there is no place for one. A capo moves the harmonics to other frets,
        # so a tab with one stays as it is.
        T::Sig::WithoutRuntime.sig { returns(Tabs::Tab) }
        def call
          return @tab if @tab.result.capo.positive?

          found = @tab.steps.each_with_index.filter_map { |step, index|
            before = high_note(step) or next
            after = harmonic(step, index:, before:) or next
            [step.tick, [before, after]]
          }
          found.empty? ? @tab : with(found.to_h)
        end

        private

        T::Sig::WithoutRuntime.sig {
          params(found: T::Hash[Integer, [Guitar::Place, Guitar::Place]]).returns(Tabs::Tab)
        }
        def with(found)
          steps = @tab.steps.map do |step|
            before, after = found[step.tick]
            before && after ? moved(step, before:, after:) : step
          end

          harmonics = found.to_set { |tick, (_, after)| [tick, after.first] }
          @tab.replaced(steps, harmonics: @tab.markings.harmonics | harmonics)
        end

        # The tune, or the highest note where nobody says what the tune is.
        T::Sig::WithoutRuntime.sig { params(step: Guitar::Step).returns(T.nilable(Guitar::Place)) }
        def high_note(step)
          sung = @tab.markings.lead[step.tick]
          place = step.shape.places.find { |pitch, _, _| pitch == sung } if sung
          place ||= step.shape.places.max if @tab.markings.lead.empty?
          place if place && place[2] >= HIGH && seconds(step, pitch: place[0]) >= LONG
        end

        T::Sig::WithoutRuntime.sig { params(step: Guitar::Step, pitch: Integer).returns(Float) }
        def seconds(step, pitch:)
          @tab.clock.seconds_at(step.ends.fetch(pitch)) - @tab.clock.seconds_at(step.tick)
        end

        # A harmonic for this note that the hand can reach, the furthest down the neck first.
        T::Sig::WithoutRuntime.sig {
          params(step: Guitar::Step, index: Integer, before: Guitar::Place).returns(T.nilable(Guitar::Place))
        }
        def harmonic(step, index:, before:)
          others = step.shape.places - [before]
          ringing = held(index) + others
          choices(before, long: seconds(step, pitch: before[0]) >= LONGER).find { |place|
            free?(place, before:, step:, index:, ringing:) &&
              reaches?(place, ringing:) &&
              Guitar::Hand.yardstick.finger([*others, place].sort)
          }
        end

        T::Sig::WithoutRuntime.sig { params(before: Guitar::Place, long: T::Boolean).returns(T::Array[Guitar::Place]) }
        def choices(before, long:)
          pitch, string, fret = before
          natural = @tuning.each_with_index.flat_map { |open, on|
            NATURAL.filter_map { |touched, above| [pitch, on, touched] if open + above == pitch }
          }
          held = fret - ARTIFICIAL
          artificial = long && held.positive? ? [[pitch, string, held]] : []
          natural.sort_by(&:last) + artificial
        end

        # Notes from before that are still held.
        T::Sig::WithoutRuntime.sig { params(index: Integer).returns(T::Array[Guitar::Place]) }
        def held(index)
          now = T.must(@tab.steps[index]).tick
          @tab.steps.first(index).last(Guitar::STRINGS).flat_map { |step|
            step.shape.places.select { |pitch, _, _| step.ends.fetch(pitch) > now }
          }
        end

        # Whether nothing else needs the string while the harmonic rings.
        T::Sig::WithoutRuntime.sig do
          params(
            place: Guitar::Place,
            before: Guitar::Place,
            step: Guitar::Step,
            index: Integer,
            ringing: T::Array[Guitar::Place]
          )
            .returns(T::Boolean)
        end
        def free?(place, before:, step:, index:, ringing:)
          return false if (ringing - [before]).any? { |other| other[1] == place[1] }

          stop = step.ends.fetch(before[0])
          later = @tab.steps.drop(index + 1).take_while { |following| following.tick < stop }
          later.none? { |following| following.shape.strings.include?(place[1]) }
        end

        T::Sig::WithoutRuntime.sig {
          params(place: Guitar::Place, ringing: T::Array[Guitar::Place]).returns(T::Boolean)
        }
        def reaches?(place, ringing:)
          frets = [place, *ringing].map(&:last).select(&:positive?)
          T.must(frets.max) - T.must(frets.min) < Guitar::Hand::POSITION
        end

        T::Sig::WithoutRuntime.sig {
          params(step: Guitar::Step, before: Guitar::Place, after: Guitar::Place).returns(Guitar::Step)
        }
        def moved(step, before:, after:)
          places = [*(step.shape.places - [before]), after].sort
          shape = T.must(Guitar::Hand.yardstick.finger(places))
          Guitar::Step.new(tick: step.tick, ends: step.ends, shape:, cost: step.cost)
        end
      end
    end
  end
end
