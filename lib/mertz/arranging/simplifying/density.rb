# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Simplifying
      # Which grips there is time for, by how fast the music goes.
      #
      # A hand takes so many new grips a second and no more, so the faster the music goes, the fewer there are to a stroke.
      # Music for guitar says what the harmony is with a bass, an open string and single notes then. So each phrase gets as many
      # grips as guitar music has at its speed. They go to the first beats, then to the strong ones, then to other beats,
      # and the rest are only implied.
      #
      # The numbers come from 116 pieces of Grade 5 to 8, four measures at a time. Three passages of four put down two fingers or
      # more no more than 0.9 times a second, be it at 2.5 strokes a second or at 4.5. That is 34 and 22 of 100 strokes. At 5.5
      # it is 0.5 times, or 9 of 100, and at 6.5 it is 0.35, or 5.
      class Density
        extend T::Sig

        # New grips a second, up to so many strokes a second, and what each one more takes from that. Some are left at any
        # speed.
        GRIPS = 0.9
        FAST = 4.5
        FASTER = 0.27
        LEAST = 0.2

        # A longer phrase is looked at in parts, so that a change of speed or texture shows. In measures.
        LONG = 4

        # With fewer fingers to put down it is no grip.
        FINGERS = 2

        # tab is the version with everything in it.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).void }
        def initialize(tab)
          @tab = tab
        end

        # Ticks of the grips that there is no time for. None if nobody knows what the tune is, since then nobody knows what
        # may go.
        T::Sig::WithoutRuntime.sig { returns(T::Set[Integer]) }
        def implied
          @implied ||= T.let(
            @tab.markings.lead.empty? ? Set.new : passages.flat_map { |passage| over(passage) }.to_set,
            T.nilable(T::Set[Integer])
          )
        end

        # How many new grips a second there may be at so many strokes a second.
        T::Sig::WithoutRuntime.sig { params(speed: Float).returns(Float) }
        def self.grips(speed) = [GRIPS - FASTER * [speed - FAST, 0].max, LEAST].max

        private

        # The steps of each phrase, or of each part of a long one.
        T::Sig::WithoutRuntime.sig { returns(T::Array[T::Array[Guitar::Step]]) }
        def passages
          parts = Voices::Phrases.of(@tab).flat_map { |phrase| phrase.each_slice(LONG).to_a }
          parts.map { |part|
            first, last = T.must(part.first).start, T.must(part.last).stop
            @tab.steps.select { |step| step.tick >= first && step.tick < last }
          }
        end

        # Ticks of the grips that are too many in a passage, those that are missed least.
        T::Sig::WithoutRuntime.sig { params(steps: T::Array[Guitar::Step]).returns(T::Array[Integer]) }
        def over(steps)
          return [] if steps.empty?

          found = steps.select { |step| grips.include?(step.tick) }
          time = seconds(steps)
          most = (Density.grips(steps.size / time) * time).ceil
          found.sort_by { |step| [weight(step.tick), step.tick] }.drop(most).map(&:tick)
        end

        # How long the measures of a passage take.
        T::Sig::WithoutRuntime.sig { params(steps: T::Array[Guitar::Step]).returns(Float) }
        def seconds(steps)
          from, to = [T.must(steps.first), T.must(steps.last)].map { |step| @tab.measure_at(step.tick) }
          @tab.clock.seconds_at(T.must(to).stop) - @tab.clock.seconds_at(T.must(from).start)
        end

        # The first beats matter most.
        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(Integer) }
        def weight(tick)
          measure = @tab.measure_at(tick)
          return 0 if tick == measure.start || tick == T.must(@tab.steps.last).tick
          return 1 if measure.on_strong_beat?(tick)

          measure.on_beat?(tick) ? 2 : 3
        end

        # Ticks where two fingers or more have to be put down that weren't there before.
        T::Sig::WithoutRuntime.sig { returns(T::Set[Integer]) }
        def grips
          @grips ||= T.let(
            begin
              held = T.let([], T::Array[Guitar::Place])
              found = @tab.steps.select { |step|
                down = step.shape.places.select { |_, _, fret| fret.positive? }
                fresh = (down - held).size
                held = down if down.any?
                fresh >= FINGERS
              }
              found.to_set(&:tick)
            end,
            T.nilable(T::Set[Integer])
          )
        end
      end
    end
  end
end
