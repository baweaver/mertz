# typed: strict
# frozen_string_literal: true

module Mertz
  # Finds the harmony of a score, and adds to it.
  #
  #   ChordFinder  the chord under each bar
  #   Blender      ways to get from one chord to another
  #   ChordFiller  inner notes between a melody and a bass
  #   BassWriter   the bass that a line implies
  #   Thinner      what to drop from a chord that is too big
  #   KeyAdvisor   keys and tunings that suit a piece
  module Harmonizing
  end
end

require_relative "harmonizing/chord_finder"
require_relative "harmonizing/blender"
require_relative "harmonizing/chord_filler"
require_relative "harmonizing/bass_writer"
require_relative "harmonizing/thinner"
require_relative "harmonizing/key_advisor"
