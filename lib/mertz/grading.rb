# typed: strict
# frozen_string_literal: true

module Mertz
  # How hard music is.
  #
  #   Grade     how hard each measure of a tab is, and all of it
  #   Learning  how much there is to learn in it
  #   Abrsm     about which ABRSM grade that is
  #   Spikes    where a tab suddenly gets harder
  #   Natural   how hard the music was before anyone arranged it
  #   Demand    how hard it is for the player it was written for
  module Grading
  end
end

require_relative "grading/grade"
require_relative "grading/learning"
require_relative "grading/abrsm"
require_relative "grading/natural"
require_relative "grading/spikes"
require_relative "grading/demand"
