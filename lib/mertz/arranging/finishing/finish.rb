# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Finishing
      # The last touches to a tab: a steady fingering, no jump that is out of reach, an accompaniment that rings, fingers
      # that stay on what they hold, and tremolo and harmonics if they are wanted.
      class Finish < T::Struct
        extend T::Sig

        # The pattern to play long notes with, such as "pami".
        const :tremolo, T.nilable(String)
        const :harmonics, T::Boolean, default: false

        # An easy tab goes without tremolo. What was written for a guitar rings for as long as it says. song is what the
        # tab is made from, if notes went or moved on the way. Only then may more of them.
        sig {
          params(tab: Tabs::Tab, easy: T::Boolean, arranged: T::Boolean, song: T.nilable(Songs::Midi::Song))
            .returns(Tabs::Tab)
        }
        def call(tab, easy: false, arranged: false, song: nil)
          tab = Steady.of(tab)
          tab = Jumps.without(tab).compared(song) if song
          tab = Ringing.of(tab) if arranged
          # What is played as it was written keeps its strings, unless no hand gets from one to the next.
          tab = Guitar::Fingering.of(tab) if arranged || Jumps.any?(tab)
          pattern = tremolo
          tab = Tremolo.new(tab, pattern:).call if pattern && !easy
          harmonics ? Harmonics.new(tab).call : tab
        end
      end
    end
  end
end
