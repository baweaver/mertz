# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    # Easier versions of a tab.
    #
    #   Simplifier  leaves notes out until a tab is under a ceiling
    #   Allowance   how hard each part of it may be, and how hard it is
    #   Shedding    which notes go, and in which order
    #   Way         how to have less of a piece all through
    #   Density     which grips there is time for at the speed of the music
    #   Settling    a rest for the left hand where it has too many new grips in a row
    #   Thirds      the third of a chord, put back where the hand is there already
    #   Notebook    what was worked out already, so that nothing is worked out twice
    #   Levels      a tab for easy, middling and advanced players
    #   WithinGrade a version that stays below a grade
    #   Climax      the high point, which may stay harder
    #   Height      phrases that lie too high up the neck
    module Simplifying
    end
  end
end

require_relative "simplifying/climax"
require_relative "simplifying/height"
require_relative "simplifying/notebook"
require_relative "simplifying/allowance"
require_relative "simplifying/way"
require_relative "simplifying/density"
require_relative "simplifying/shedding"
require_relative "simplifying/settling"
require_relative "simplifying/thirds"
require_relative "simplifying/simplifier"
require_relative "simplifying/within_grade"
require_relative "simplifying/levels"
