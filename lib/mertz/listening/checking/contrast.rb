# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Checking
      # What is different all through a tab from the recording it was made of, which no single
      # place shows: where it lies, how much rings, and whether it gets louder and softer.
      class Contrast
        extend T::Sig

        # Semitones that the tune may lie from where it was. A guitar can't follow a piano all
        # the way up, but further than this it is buried.
        FAR = 14

        # The share of the notes ringing at once that has to be left. A guitar has fewer strings
        # than an orchestra has players.
        RINGING = 0.6

        # Measures for each dynamic at least, if a recording has any.
        SELDOM = 40

        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, reading: Sections::Reading).void }
        def initialize(tab, reading:)
          @tab = tab
          @reading = reading
        end

        # In words, or nothing if they are alike.
        T::Sig::WithoutRuntime.sig { returns(T::Array[String]) }
        def call
          far = lower_by
          [
            ("The tune lies #{far} semitones below the recording, where it is hard to hear." if far > FAR),
            ("Only #{(100 * ringing).round}% as many notes ring together as in the recording." if ringing < RINGING),
            ("It has hardly any dynamics, though the recording gets louder and softer." if flat?)
          ].compact
        end

        # From the middle of the tune in the recording to that in the tab.
        T::Sig::WithoutRuntime.sig { returns(Integer) }
        def lower_by
          tune = T.must(@reading.song.tracks.first).map(&:last)
          lead = @tab.markings.lead.values
          tune.empty? || lead.empty? ? 0 : middle(tune) - middle(lead)
        end

        # Notes that sound at once, as a share of those in the recording.
        T::Sig::WithoutRuntime.sig { returns(Float) }
        def ringing
          together(@tab.steps.flat_map { |step| step.ends.map { |pitch, stop| [step.tick, stop, pitch] } }) /
            [together(@reading.song.notes), Float::EPSILON].max
        end

        private

        T::Sig::WithoutRuntime.sig { params(pitches: T::Array[Integer]).returns(Integer) }
        def middle(pitches) = T.must(pitches.sort[pitches.size / 2])

        T::Sig::WithoutRuntime.sig {
          params(spans: T::Array[[Songs::Midi::Tick, Songs::Midi::Tick, Integer]]).returns(Float)
        }
        def together(spans)
          spans.sum(0.0) { |start, stop, _| (stop - start).to_f } / [@reading.grid.finish, 1].max
        end

        T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
        def flat?
          dynamics = @reading.song.dynamics_of
          dynamics.size > 1 && @tab.markings.cues.count(&:dynamic) * SELDOM < @tab.measures.size
        end
      end
    end
  end
end
