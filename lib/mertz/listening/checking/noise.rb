# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Checking
      # How much of a tab is music from the recording, and how much is noise that was taken for
      # notes. In thirteen songs that were each heard in two recordings, a quiet note was in both
      # nearly as often as a loud one, so being quiet is no sign of noise. Lying a semitone next
      # to something louder is.
      class Noise
        extend T::Sig

        # Decibels for a tenfold ratio, and the most that is said.
        DECIBELS = 10
        CLEANEST = 30.0

        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, reading: Sections::Reading).void }
        def initialize(tab, reading:)
          @notes = T.let(
            tab.steps.flat_map { |step| step.shape.pitches.map { |pitch| [step.tick, pitch] } },
            T::Array[[Integer, Integer]]
          )
          @witness = T.let(Witness.for(reading, tab:), Witness)
        end

        # The notes that nothing in the recording speaks for, as [tick, pitch].
        T::Sig::WithoutRuntime.sig { returns(T::Array[[Integer, Integer]]) }
        def notes
          @noise ||= T.let(
            @notes.reject { |tick, pitch| @witness.there?(tick, pitch:) && @witness.starts?(tick, pitch:) },
            T.nilable(T::Array[[Integer, Integer]])
          )
        end

        # From 0 to 1.
        T::Sig::WithoutRuntime.sig { returns(Float) }
        def share = notes.size.fdiv([@notes.size, 1].max)

        # Signal to noise in decibels: at 10 there are ten good notes for each doubtful one.
        T::Sig::WithoutRuntime.sig { returns(Float) }
        def ratio
          return CLEANEST if notes.empty?

          [DECIBELS * Math.log10([@notes.size - notes.size, 1].max.fdiv(notes.size)), CLEANEST].min
        end

        T::Sig::WithoutRuntime.sig { returns(String) }
        def to_s = "#{ratio.round} dB, with #{notes.size} of #{@notes.size} notes in doubt"
      end
    end
  end
end
