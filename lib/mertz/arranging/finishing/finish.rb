# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Finishing
      # The last touches to a tab: a steady fingering, an accompaniment that rings, fingers that stay on what they
      # hold, and tremolo and harmonics if they are wanted.
      class Finish < T::Struct
        extend T::Sig

        # The pattern to play long notes with, such as "pami".
        const :tremolo, T.nilable(String)
        const :harmonics, T::Boolean, default: false

        # An easy tab goes without tremolo. What was written for a guitar rings for as long as it says.
        sig { params(tab: Tabs::Tab, easy: T::Boolean, arranged: T::Boolean).returns(Tabs::Tab) }
        def call(tab, easy: false, arranged: false)
          tab = Steady.of(tab)
          tab = Ringing.of(tab) if arranged
          tab = Guitar::Fingering.of(tab) if arranged
          pattern = tremolo
          tab = Tremolo.new(tab, pattern:).call if pattern && !easy
          harmonics ? Harmonics.new(tab).call : tab
        end
      end
    end
  end
end
