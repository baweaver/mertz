# typed: strict
# frozen_string_literal: true

module Mertz
  # The instrument, and the two hands that play it. Strings count from 0, the low E.
  #
  #   Fretboard     shapes for one chord, measured in millimeters
  #   Hand          what the left hand can hold, and what it costs to get there
  #   Solver        the cheapest fingering for a whole piece
  #   ChordChanges  what a change from one grip to the next costs
  #   Patterns      arpeggios and scales, which a hand plays without thinking of each note
  #   Plucking      which finger of the other hand plays each note
  module Guitar
    # The open strings.
    LOW_E = 40
    OPEN_A = 45
    OPEN_D = 50
    OPEN_G = 55
    OPEN_B = 59
    HIGH_E = 64
  end
end

require_relative "guitar/fretboard"
require_relative "guitar/hand"
require_relative "guitar/solver"
require_relative "guitar/patterns"
require_relative "guitar/plucking"
require_relative "guitar/chord_changes"
