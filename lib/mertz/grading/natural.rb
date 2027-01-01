# typed: strict
# frozen_string_literal: true

module Mertz
  module Grading
    # How hard music is before anyone arranges it: every note as the composer wrote it, on
    # one guitar. The gap to the finished tab says how much an arrangement had to give up.
    class Natural < T::Struct
      extend T::Sig

      # On the scale of Grade#strain, which goes past 10.
      const :strain, Float

      # The share of the notes that no hand can reach.
      const :out_of_reach, Float
      const :notes, Integer

      # written is the music fingered as it stands.
      T::Sig::WithoutRuntime.sig { params(written: Tabs::Tab).returns(Natural) }
      def self.of(written)
        notes = written.note_count
        new(
          strain: written.grade.strain,
          out_of_reach: written.result.dropped.size.fdiv(notes),
          notes:
        )
      end

      # The share of all the notes that a tab has.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(Float) }
      def kept(tab) = tab.steps.sum { |step| step.shape.pitches.size }.fdiv(notes)

      # Such as "61, with 17% of the notes out of reach".
      T::Sig::WithoutRuntime.sig { returns(String) }
      def to_s
        lost = (100 * out_of_reach).round
        lost.zero? ? strain.round.to_s : "#{strain.round}, with #{lost}% of the notes out of reach"
      end
    end
  end
end
