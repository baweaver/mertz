# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Sections
      # Writes the loudness of a recording as dynamics, a mark for each measure where it changes.
      # What is usual in the recording is mf, and the rest is louder or softer than that.
      class Loudness
        extend T::Sig

        # Seconds that are measured together.
        SLICE = 0.1

        # From the softest, and which of them is the usual one.
        NAMES = T.let(%w[ppp pp p mp mf f ff fff].freeze, T::Array[String])
        USUAL = 4

        # Decibels from one name to the next. They are closer than in a concert, since recordings
        # are made to be heard in a car.
        APART = 3.5

        # A measure has to be this much further than halfway to the next name to get it, so that
        # marks don't flicker.
        SURE = 0.2

        # As quiet as it gets.
        SILENCE = 1e-6
        DECIBELS = 20

        T::Sig::WithoutRuntime.sig { params(recording: Recording).returns(Loudness) }
        def self.of(recording)
          size = (SLICE * recording.rate).round
          new(
            recording.samples.each_slice(size).map { |slice|
              Math.sqrt(slice.sum(0.0) { |sample| sample * sample } / slice.size)
            }
          )
        end

        # levels are the average strength of each slice.
        T::Sig::WithoutRuntime.sig { params(levels: T::Array[Float]).void }
        def initialize(levels)
          @decibels = T.let(
            levels.map { |level| DECIBELS * Math.log10([level, SILENCE].max) },
            T::Array[Float]
          )
        end

        T::Sig::WithoutRuntime.sig do
          params(measures: T::Array[Songs::Measure], grid: Timing::Grid)
            .returns(T::Array[Songs::Dynamics::Change])
        end
        def dynamics(measures, grid:)
          levels = measures.map { |measure| level(grid.time_at(measure.start), grid.time_at(measure.stop)) }
          usual = middle(levels)
          step = T.let(USUAL, Integer)
          named = measures.zip(levels).map { |measure, level|
            wanted = USUAL + (T.must(level) - usual) / APART
            step = wanted.round.clamp(0, NAMES.size - 1) if (wanted - step).abs > 0.5 + SURE
            [measure.start, T.must(NAMES[step])]
          }
          Songs::Dynamics.without_accents(Songs::Dynamics.merged(named))
        end

        private

        T::Sig::WithoutRuntime.sig { params(from: Float, to: Float).returns(Float) }
        def level(from, to)
          slices = @decibels[(from / SLICE).floor..(to / SLICE).ceil] || []
          slices.empty? ? middle(@decibels) : middle(slices)
        end

        T::Sig::WithoutRuntime.sig { params(list: T::Array[Float]).returns(Float) }
        def middle(list) = T.must(list.sort[list.size / 2])
      end
    end
  end
end
