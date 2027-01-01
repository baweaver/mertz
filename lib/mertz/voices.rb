# typed: strict
# frozen_string_literal: true

module Mertz
  # The voices in a song: which notes belong together and sing as one.
  #
  #   LeadVoice   the tune in a heap of notes
  #   FoundTune   the tune of a piece that nobody says it of
  #   Soloist     the part that the others accompany
  #   BrokenChords  notes that run through a chord under or over a tune
  #   RockingChords  a hand that goes back and forth between two chords over a tune
  #   HeldNotes   what is struck while a note of the tune is held
  #   StillTop    where the tune is in another hand than the highest notes
  #   Strands     one strand of a figure that goes between two
  #   Refrain     a tune again, once it is known how it goes
  #   InnerLines  the voices between the tune and the bass
  #   Breaths     where the phrases of a tune start
  #   Phrases     the phrases of a tab, as measures
  #   Flow        whether every voice of a tab sings on
  #   Steadiness  whether notes that belong together stay in one octave
  #   Gait        whether an accompaniment that lost notes still walks evenly
  #   Pedals      a note that comes between all the others
  #   Drones      notes that an accompaniment strikes over and over
  #   Rolls       chords that a file writes out as two
  #   Trills      trills that a file writes out
  #   TopLine     how much of the top line of the right hand a tab carries
  #   TuneBelow   where the right hand only runs on, and the left one has the tune
  module Voices
  end
end

require_relative "voices/breaths"
require_relative "voices/phrases"
require_relative "voices/lead_voice"
require_relative "voices/refrain"
require_relative "voices/inner_lines"
require_relative "voices/flow"
require_relative "voices/steadiness"
require_relative "voices/gait"
require_relative "voices/drones"
require_relative "voices/pedals"
require_relative "voices/broken_chords"
require_relative "voices/still_top"
require_relative "voices/rocking_chords"
require_relative "voices/held_notes"
require_relative "voices/strands"
require_relative "voices/found_tune"
require_relative "voices/soloist"
require_relative "voices/rolls"
require_relative "voices/trills"
require_relative "voices/top_line"
require_relative "voices/tune_below"
