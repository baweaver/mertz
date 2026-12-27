# typed: strict
# frozen_string_literal: true

module Mertz
  # Helps a player learn a tab.
  #
  #   Insights  the techniques in it, and how to practice them
  #   Practice  exercises for its hardest measures
  #   Segments  the parts that can be played as they are
  module Teaching
  end
end

require_relative "teaching/practice"
require_relative "teaching/insights"
require_relative "teaching/segments"
