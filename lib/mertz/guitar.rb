# typed: strict
# frozen_string_literal: true

module Mertz
  # The instrument, and the two hands that play it. Strings count from 0, the low E.
  #
  #   Fretboard     shapes for one chord, measured in millimeters
  #   Hand          what the left hand can hold, and what it costs to get there
  #   Solver        the cheapest fingering for a whole piece
  #   Beginnings    what it found for versions that begin alike
  #   ChordChanges  what a change from one grip to the next costs
  #   Fingering     a finger for every note, so that what is held can sound on
  #   Haste         whether the left hand gets there in time
  #   Grips         how many new grips it has to take in a row
  #   Patterns      arpeggios and scales, which a hand plays without thinking of each note
  #   Plucking      which finger of the other hand plays each note
  module Guitar
    STRINGS = 6

    # How many of them play the bass.
    BASS_STRINGS = 3

    # The fret where the neck meets the body.
    NECK_JOINT = 12

    # The tunings to try when nobody asks for one.
    USUAL_TUNINGS = T.let(%w[standard drop-d].freeze, T::Array[String])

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
require_relative "guitar/grips"
require_relative "guitar/solver"
require_relative "guitar/beginnings"
require_relative "guitar/haste"
require_relative "guitar/slurs"
require_relative "guitar/patterns"
require_relative "guitar/plucking"
require_relative "guitar/chord_changes"
require_relative "guitar/grasp"
require_relative "guitar/fingering"
