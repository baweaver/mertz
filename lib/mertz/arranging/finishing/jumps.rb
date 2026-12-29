# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Finishing
      # Takes out the jumps that no hand makes in the time there is, where no other fingering could.
      #
      # On either side of such a jump a note that accompanies the tune goes to another octave, near the hand or on an open
      # string, and out of a chord it may go for good. The tune stays, and so does something at every moment. All other
      # steps are played as they were, so nothing else about the tab changes.
      class Jumps
        extend T::Sig

        # Where a note may go. A bass goes up first, since the hand is mostly too high for it.
        OCTAVES = T.let([OCTAVE, -OCTAVE].freeze, T::Array[Integer])

        # Anything lower is a bass, even if nothing is struck over it.
        BASS_BELOW = T.let(Guitar::OPEN_G, Integer)

        sig { params(tab: Tabs::Tab).returns(Tabs::Tab) }
        def self.without(tab) = new(tab).call

        sig { params(tab: Tabs::Tab).void }
        def initialize(tab)
          @tab = tab
          @steps = T.let(tab.steps.dup, T::Array[Guitar::Step])
          @lead = T.let(tab.markings.lead, T::Hash[Integer, Integer])
        end

        sig { returns(Tabs::Tab) }
        def call
          (1...@steps.size).each { |at| mend(at) if jump?(@steps.fetch(at - 1), @steps.fetch(at)) }
          @steps == @tab.steps ? @tab : @tab.replaced(@steps)
        end

        private

        # The step that the hand jumps to changes, or else the one that it comes from. What keeps most of the notes is best.
        sig { params(at: Integer).void }
        def mend(at)
          [at, at - 1].each do |place|
            step = @steps.fetch(place)
            wanted = versions(step).lazy.filter_map { |ends| played(step, ends:, place:) }.first or next
            @steps[place] = wanted
            break
          end
        end

        # What may be struck instead: pitch => when it stops, with the fewest notes gone first.
        sig { params(step: Guitar::Step).returns(T::Array[T::Hash[Integer, Integer]]) }
        def versions(step)
          loose = step.ends.keys.select { |pitch| loose?(pitch, step:) }
          return [] if loose.empty?

          fixed = step.ends.reject { |pitch, _| loose.include?(pitch) }
          most = highest(step, fixed:)
          choices = loose.map { |pitch| places_of(pitch, most:).map { |other| [other, step.ends.fetch(pitch)] } }
          found = T.unsafe(choices.first).product(*choices.drop(1)).map { |notes| fixed.merge(notes.to_h.except(nil)) }
          found.reject(&:empty?).sort_by.with_index { |ends, index| [-ends.size, index] }
        end

        # Its own octave, those next to it, and nil for nowhere.
        sig { params(pitch: Integer, most: Integer).returns(T::Array[T.nilable(Integer)]) }
        def places_of(pitch, most:)
          [pitch, *OCTAVES.map { |by| pitch + by }.select { |other| other < most }, nil]
        end

        # Whether a note only accompanies. Where a plan marks the tune on the beats alone, the top of a step may be tune.
        sig { params(pitch: Integer, step: Guitar::Step).returns(T::Boolean) }
        def loose?(pitch, step:)
          pitch != @lead[step.tick] && (pitch < BASS_BELOW || pitch != step.ends.keys.max)
        end

        # What nothing else may reach: the top of the step, and the tune if that still sounds.
        sig { params(step: Guitar::Step, fixed: T::Hash[Integer, Integer]).returns(Integer) }
        def highest(step, fixed:)
          before = @steps.take_while { |one| one.tick < step.tick }
          sung = before.filter_map { |one|
            tune = @lead[one.tick]
            tune if tune && one.ends.fetch(tune, 0) > step.tick
          }
          T.must([fixed.keys.max, sung.last, Guitar::HIGH_E].compact.min)
        end

        # The step with other notes, if the hand gets there and away again. A string that still sounds is left alone.
        sig {
          params(step: Guitar::Step, ends: T::Hash[Integer, Integer], place: Integer).returns(T.nilable(Guitar::Step))
        }
        def played(step, ends:, place:)
          taken = sounding(step.tick) - step.shape.strings
          result = @tab.result
          shapes = Guitar::Hand.fitted.shapes_for(ends.keys.sort, tuning: @tab.tuning, capo: result.capo)
          shapes
            .lazy
            .reject { |shape| shape.strings.intersect?(taken) }
            .map { |shape| Guitar::Step.new(tick: step.tick, ends:, shape:, cost: step.cost) }
            .find { |one| within_reach?(one, place:) }
        end

        # The strings that something struck earlier still sounds on.
        sig { params(tick: Integer).returns(T::Array[Integer]) }
        def sounding(tick)
          @steps.take_while { |step| step.tick < tick }.flat_map { |step|
            step.shape.places.filter_map { |pitch, string, _| string if step.ends.fetch(pitch) > tick }
          }
        end

        sig { params(step: Guitar::Step, place: Integer).returns(T::Boolean) }
        def within_reach?(step, place:)
          before = @steps[place - 1] if place.positive?
          after = @steps[place + 1]
          !(before && jump?(before, step)) && !(after && jump?(step, after))
        end

        # An open string gives the hand time to move.
        sig { params(from: Guitar::Step, to: Guitar::Step).returns(T::Boolean) }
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
