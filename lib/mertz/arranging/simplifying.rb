# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    # Easier versions of a tab.
    #
    #   Simplifier  leaves notes out until a tab is under a ceiling
    #   Allowance   how hard each part of it may be, and how hard it is
    #   Shedding    which notes go, and in which order
    #   Levels      a tab for easy, middling and advanced players
    #   Climax      the high point, which may stay harder
    #   Height      phrases that lie too high up the neck
    module Simplifying
    end
  end
end

require_relative "simplifying/climax"
require_relative "simplifying/height"
require_relative "simplifying/allowance"
require_relative "simplifying/shedding"
require_relative "simplifying/simplifier"
require_relative "simplifying/levels"
