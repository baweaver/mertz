# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Solo
      # Whether one hand can hold two notes at once. A tune at the tenth fret leaves no way to a bass at the
      # first, but the same bass an octave higher is next to it.
      class Reach
        extend T::Sig

        T::Sig::WithoutRuntime.sig { params(tuning: String).void }
        def initialize(tuning)
          @tuning = T.let(Guitar::Fretboard.parse_tuning(tuning), T::Array[Integer])
          @known = T.let({}, T::Hash[[Integer, Integer], T::Boolean])
        end

        T::Sig::WithoutRuntime.sig { params(low: Integer, high: Integer).returns(T::Boolean) }
        def both?(low, high)
          return true if low == high

          @known.fetch([low, high]) { @known[[low, high]] = playable?(low, high) }
        end

        private

        T::Sig::WithoutRuntime.sig { params(low: Integer, high: Integer).returns(T::Boolean) }
        def playable?(low, high)
          Guitar::Hand.yardstick.shapes_for([low, high].sort, tuning: @tuning).any?
        end
      end
    end
  end
end
