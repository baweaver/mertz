# typed: strict
# frozen_string_literal: true

module Mertz
  # Scores in MusicXML.
  #
  #   Reader    turns a file into notes and bars
  #   Score     those notes and bars, at sounding pitch
  #   Credits   its title and composer
  #   Writer    adds notes to a score
  #   MusicXml  what everything that writes MusicXML shares
  module Scores
  end
end

require_relative "scores/music_xml"
require_relative "scores/reader"
require_relative "scores/score"
require_relative "scores/credits"
require_relative "scores/writer"
