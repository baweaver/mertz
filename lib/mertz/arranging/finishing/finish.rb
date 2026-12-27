# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Finishing
      # The last touches to a tab: a steady fingering, and tremolo and harmonics if they are wanted.
      class Finish < T::Struct
        extend T::Sig

        # The pattern to play long notes with, such as "pami".
        const :tremolo, T.nilable(String)
        const :harmonics, T::Boolean, default: false

        # An easy tab goes without tremolo.
        sig { params(tab: Tabs::Tab, easy: T::Boolean).returns(Tabs::Tab) }
        def call(tab, easy: false)
          tab = Steady.of(tab)
          pattern = tremolo
          tab = Tremolo.new(tab, pattern:).call if pattern && !easy
          harmonics ? Harmonics.new(tab).call : tab
        end
      end
    end
  end
end
