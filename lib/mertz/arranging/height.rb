# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    # Whether a phrase lies too high up the neck. A few notes past the limit are all right, and
    # a whole phrase of them isn't.
    class Height
      extend T::Sig

      # Anything up to this fret on the first string is fine, and up to FEW_FRETS for a few
      # notes.
      FREE_FRETS = 12
      FEW_FRETS = 15

      # The share of a phrase's notes that may lie between the two.
      FEW = 0.25

      sig { params(tuning: T::Array[Integer]).void }
      def initialize(tuning)
        @lowest = T.let(T.must(tuning.first), Integer)
        @first_string = T.let(T.must(tuning.last), Integer)
      end

      # Whether a phrase should come down an octave, and has the room. limit is a fret on the
      # first string.
      sig { params(sung: T::Array[Integer], limit: Integer).returns(T::Boolean) }
      def comes_down?(sung, limit:)
        return false if sung.empty?

        T.must(sung.min) - OCTAVE >= @lowest && too_high?(sung, limit:)
      end

      private

      # A limit below FREE_FRETS is there for a beginner, and holds for every note.
      sig { params(sung: T::Array[Integer], limit: Integer).returns(T::Boolean) }
      def too_high?(sung, limit:)
        frets = sung.map { |pitch| pitch - @first_string }
        over = frets.count { |fret| fret > limit }
        return over.positive? if limit < FREE_FRETS

        over > FEW * frets.size || T.must(frets.max) > limit + FEW_FRETS - FREE_FRETS
      end
    end
  end
end
