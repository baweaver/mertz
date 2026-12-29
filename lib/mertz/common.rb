# typed: strict
# frozen_string_literal: true

module Mertz
  # What several parts of Mertz share, and that has nothing to do with music.
  #
  #   Value         what makes two small values equal
  #   Neighbors     a list two at a time
  #   Sorting       sorting that keeps ties in their order
  #   Statistics    the few sums that measurements share
  #   CheapestPath  one choice for each step, so that all of them cost least
  #   ShortestList  the few options that everybody can do with
  #   Surroundings  a list in which every place sees what is around it
  #   Programs      other programs, such as ffmpeg
  #   Installer     the program that installs others, such as Homebrew
  module Common
  end
end

require_relative "common/value"
require_relative "common/neighbors"
require_relative "common/sorting"
require_relative "common/statistics"
require_relative "common/cheapest_path"
require_relative "common/shortest_list"
require_relative "common/surroundings"
require_relative "common/programs"
require_relative "common/installer"
