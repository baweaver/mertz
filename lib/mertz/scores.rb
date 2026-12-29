# typed: strict
# frozen_string_literal: true

module Mertz
  # Scores in MusicXML.
  #
  #   Reader    turns a file into notes and bars
  #   GuitarPage  whether it is guitar music that doesn't say it sounds an octave lower
  #   Score     those notes and bars, at sounding pitch
  #   Signs     its repeats, endings and jumps
  #   Route     the order in which those have its measures played
  #   Credits   its title and composer
  #   Writer    adds notes to a score
  #   MusicXml  what everything that writes MusicXML shares
  module Scores
  end
end

require_relative "scores/music_xml"
require_relative "scores/reader"
require_relative "scores/guitar_page"
require_relative "scores/score"
require_relative "scores/signs"
require_relative "scores/route"
require_relative "scores/credits"
require_relative "scores/writer"
