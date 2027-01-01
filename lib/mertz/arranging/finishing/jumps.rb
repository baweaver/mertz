# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Finishing
      # Takes out the jumps that no hand makes in the time there is, where no other fingering could.
      #
      # On either side of such a jump a note that accompanies the tune goes to another octave, near the hand or on an open
      # string, and out of a chord it may go for good. Something stays at every moment, and all other steps are played as
      # they were.
      #
      # The tune stays too, unless the jump is its own. A pianist can end a phrase in the middle of the keyboard and strike
      # the next note two octaves higher an eighth later. Then one of the two goes to the other octave, if that leaves the
      # tune with less of a leap on both sides.
      class Jumps
        extend T::Sig

        # Where a note may go. A bass goes up first, since the hand is mostly too high for it.
        OCTAVES = T.let([OCTAVE, -OCTAVE].freeze, T::Array[Integer])

        # Anything lower is a bass, even if nothing is struck over it.
        BASS_BELOW = T.let(Guitar::OPEN_G, Integer)

        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(Tabs::Tab) }
        def self.without(tab) = new(tab).call

        # Whether no hand makes one of the jumps in the time.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T::Boolean) }
        def self.any?(tab) = new(tab).places.any?

        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).void }
        def initialize(tab)
          @tab = tab
          @steps = T.let(tab.steps.dup, T::Array[Guitar::Step])
          @lead = T.let(tab.markings.lead.dup, T::Hash[Integer, Integer])
        end

        T::Sig::WithoutRuntime.sig { returns(Tabs::Tab) }
        def call
          (1...@steps.size).each { |at| mend(at) if jump_to?(at) }
          return @tab if @steps == @tab.steps

          steps = @steps.map(&:apart)
          Guitar::Step.release(steps)
          @tab.replaced(steps, lead: @lead)
        end

        # The steps that come after one.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
        def places = (1...@steps.size).select { |at| jump_to?(at) }

        private

        T::Sig::WithoutRuntime.sig { params(at: Integer).returns(T::Boolean) }
        def jump_to?(at) = jump?(@steps.fetch(at - 1), @steps.fetch(at))

        # The step that the hand jumps to changes, or else the one that it comes from. What keeps most of the notes is best.
        T::Sig::WithoutRuntime.sig { params(at: Integer).void }
        def mend(at)
          places = [at, at - 1]
          return if places.any? { |place| change(place, @steps.fetch(place)) } || change_two(at)

          one, other = places.map { |place| tune_of(@steps.fetch(place)) }
          move_tune(places) if one && other && (one - other).abs > OCTAVE
        end

        # The note of the tune that a step has. A full version can lack one that fits on no string with the rest.
        T::Sig::WithoutRuntime.sig { params(step: Guitar::Step).returns(T.nilable(Integer)) }
        def tune_of(step)
          pitch = @lead[step.tick]
          pitch if pitch && step.ends.key?(pitch)
        end

        # Plays a step in another way, if there is one. step has the notes to choose from.
        T::Sig::WithoutRuntime.sig { params(place: Integer, step: Guitar::Step).returns(T::Boolean) }
        def change(place, step)
          wanted = versions(step).lazy.filter_map { |ends| played(step, ends:, place:) }.first or return false
          @steps[place] = wanted
          true
        end

        # Plays a step in another way together with the one after it. A note between two that lie far apart can be within
        # reach of the first, and the second is on another string there.
        T::Sig::WithoutRuntime.sig { params(at: Integer).returns(T::Boolean) }
        def change_two(at)
          step, following = @steps[at], @steps[at + 1]
          return false unless step && following

          done = versions(step).any? { |ends|
            ways(step, ends:).any? { |one|
              @steps[at] = one
              !jump?(@steps.fetch(at - 1), one) && change(at + 1, following)
            }
          }
          @steps[at] = step unless done
          done
        end

        # Puts one of these notes of the tune in the octave that is nearer to those around it, where that helps the most.
        T::Sig::WithoutRuntime.sig { params(places: T::Array[Integer]).void }
        def move_tune(places)
          ways = places.product(OCTAVES).map { |place, by| [place, by, smoother(@steps.fetch(place), by:)] }
          ways.select { |_, _, gain| gain.positive? }.sort_by { |_, _, gain| -gain }.any? { |place, by, _|
            lift(place, by:)
          }
        end

        # How many semitones less the tune leaps with a note in another octave.
        T::Sig::WithoutRuntime.sig { params(step: Guitar::Step, by: Integer).returns(Integer) }
        def smoother(step, by:)
          pitch = @lead.fetch(step.tick)
          leaps(pitch, step:) - leaps(pitch + by, step:)
        end

        # Plays a step with its tune in another octave, if a hand can.
        T::Sig::WithoutRuntime.sig { params(place: Integer, by: Integer).returns(T::Boolean) }
        def lift(place, by:)
          step = @steps.fetch(place)
          pitch = @lead.fetch(step.tick)
          @lead[step.tick] = pitch + by
          ends = step.ends.except(pitch).merge(pitch + by => step.ends.fetch(pitch))
          moved = Guitar::Step.new(tick: step.tick, ends:, shape: step.shape, cost: step.cost)
          change(place, moved).tap { |done| @lead[step.tick] = pitch unless done }
        end

        # The semitones from the notes of the tune on both sides to a pitch.
        T::Sig::WithoutRuntime.sig { params(pitch: Integer, step: Guitar::Step).returns(Integer) }
        def leaps(pitch, step:)
          before = @lead.keys.select { |tick| tick < step.tick }.max
          after = @lead.keys.select { |tick| tick > step.tick }.min
          [before, after].compact.sum { |tick| (@lead.fetch(tick) - pitch).abs }
        end

        # What may be struck instead: pitch => when it stops, with the fewest notes gone first.
        T::Sig::WithoutRuntime.sig { params(step: Guitar::Step).returns(T::Array[T::Hash[Integer, Integer]]) }
        def versions(step)
          loose = step.ends.keys.select { |pitch| loose?(pitch, step:) }
          return [step.ends] if loose.empty?

          fixed = step.ends.reject { |pitch, _| loose.include?(pitch) }
          most = highest(step, fixed:)
          choices = loose.map { |pitch| places_of(pitch, most:).map { |other| [other, step.ends.fetch(pitch)] } }
          found = T.unsafe(choices.first).product(*choices.drop(1)).map { |notes| fixed.merge(notes.to_h.except(nil)) }
          found.reject(&:empty?).sort_by.with_index { |ends, index| [-ends.size, index] }
        end

        # Its own octave, those next to it, and nil for nowhere.
        T::Sig::WithoutRuntime.sig { params(pitch: Integer, most: Integer).returns(T::Array[T.nilable(Integer)]) }
        def places_of(pitch, most:)
          [pitch, *OCTAVES.map { |by| pitch + by }.select { |other| other < most }, nil]
        end

        # Whether a note only accompanies. Where a plan marks the tune on the beats alone, the top of a step may be tune.
        T::Sig::WithoutRuntime.sig { params(pitch: Integer, step: Guitar::Step).returns(T::Boolean) }
        def loose?(pitch, step:)
          pitch != @lead[step.tick] && (pitch < BASS_BELOW || pitch != step.ends.keys.max)
        end

        # What nothing else may reach: the top of the step, and the tune if that still sounds.
        T::Sig::WithoutRuntime.sig { params(step: Guitar::Step, fixed: T::Hash[Integer, Integer]).returns(Integer) }
        def highest(step, fixed:)
          before = @steps.take_while { |one| one.tick < step.tick }
          sung = before.filter_map { |one|
            tune = @lead[one.tick]
            tune if tune && one.ends.fetch(tune, 0) > step.tick
          }
          T.must([fixed.keys.max, sung.last, Guitar::HIGH_E].compact.min)
        end

        # The step with other notes, if the hand gets there and away again.
        T::Sig::WithoutRuntime.sig {
          params(step: Guitar::Step, ends: T::Hash[Integer, Integer], place: Integer).returns(T.nilable(Guitar::Step))
        }
        def played(step, ends:, place:) = ways(step, ends:).find { |one| within_reach?(one, place:) }

        # All the ways to play a step with other notes. A string that still sounds is left alone.
        T::Sig::WithoutRuntime.sig {
          params(step: Guitar::Step, ends: T::Hash[Integer, Integer]).returns(T::Enumerator::Lazy[Guitar::Step])
        }
        def ways(step, ends:)
          taken = sounding(step.tick, besides: ends.keys) - step.shape.strings
          Guitar::Hand
            .fitted
            .shapes_for(ends.keys.sort, tuning: @tab.tuning, capo: @tab.result.capo)
            .lazy
            .reject { |shape| shape.strings.intersect?(taken) }
            .map { |shape| Guitar::Step.new(tick: step.tick, ends:, shape:, cost: step.cost) }
        end

        # The strings that something struck earlier still sounds on. A note that is struck again can have its own.
        T::Sig::WithoutRuntime.sig { params(tick: Integer, besides: T::Array[Integer]).returns(T::Array[Integer]) }
        def sounding(tick, besides:)
          @steps.take_while { |step| step.tick < tick }.flat_map { |step|
            step.shape.places.filter_map { |pitch, string, _|
              string if step.ends.fetch(pitch) > tick && !besides.include?(pitch)
            }
          }
        end

        T::Sig::WithoutRuntime.sig { params(step: Guitar::Step, place: Integer).returns(T::Boolean) }
        def within_reach?(step, place:)
          before = @steps[place - 1] if place.positive?
          after = @steps[place + 1]
          !(before && jump?(before, step)) && !(after && jump?(step, after))
        end

        # An open string gives the hand time to move.
        T::Sig::WithoutRuntime.sig { params(from: Guitar::Step, to: Guitar::Step).returns(T::Boolean) }
        def jump?(from, to)
          return false if from.shape.frets.empty? || to.shape.frets.empty?

          clock = @tab.clock
          Guitar::Haste.too_far?(
            Guitar::Haste.gap(from: from.shape.frets, to: to.shape.frets),
            ticks: to.tick - from.tick,
            seconds: clock.seconds_at(to.tick) - clock.seconds_at(from.tick)
          )
        end
      end
    end
  end
end
