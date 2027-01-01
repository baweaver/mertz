# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Simplifying
      # How to have less of a piece all through, so that every measure goes the way its neighbors go.
      class Way < T::Struct
        extend T::Sig

        # When something may accompany the tune: whenever it was written, on every eighth note or on every beat.
        PACES = T.let(%i[written eighths beats].freeze, T::Array[Symbol])

        const :pace, Symbol, default: :written

        # What every measure sheds, as a step of Shedding, however easy it is.
        const :least, Integer, default: 0

        # Whether the tune and what accompanies it take turns, and are only struck together on the strong beats.
        const :apart, T::Boolean, default: false

        # Whether the accompaniment has the rhythm that was written.
        T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
        def running? = pace == :written

        # Whether it may be struck there.
        T::Sig::WithoutRuntime.sig { params(tick: Integer, measure: Songs::Measure).returns(T::Boolean) }
        def plays?(tick, measure:)
          case pace
          when :eighths
            ((tick - measure.start) % EIGHTH).zero?
          when :beats
            measure.on_beat?(tick)
          else
            true
          end
        end
      end
    end
  end
end
