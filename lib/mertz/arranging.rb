# typed: strict
# frozen_string_literal: true

module Mertz
  # Turns a song into a tab for guitar. Notes may go or change octave.
  #
  #   Converter    fingers a song as it is written
  #   Solo         a tune over a bass that rings
  #   Piano        a piano piece, following a plan
  #   Comparison   which of those carries the tune, and can be played
  #   Simplifying  easier versions of a tab
  #   Finishing    tremolo, harmonics and steady fingerings
  module Arranging
  end
end

require_relative "arranging/converter"
require_relative "arranging/simplifying"
require_relative "arranging/finishing"
require_relative "arranging/solo"
require_relative "arranging/piano"
require_relative "arranging/comparison"
