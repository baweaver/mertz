# typed: strict
# frozen_string_literal: true

require "sorbet-runtime"

# Music theory, harmony and arranging for classical guitar.
module Mertz
  extend T::Sig

  class Error < StandardError
  end

  DATA = T.let(File.expand_path("../data", __dir__), String)
end

require_relative "mertz/version"
require_relative "mertz/value"
require_relative "mertz/neighbors"
require_relative "mertz/programs"
require_relative "mertz/interval"
require_relative "mertz/pitch"
require_relative "mertz/pitch_class"
require_relative "mertz/scale"
require_relative "mertz/chord"
require_relative "mertz/music_xml"
require_relative "mertz/score_reader"
require_relative "mertz/score"
require_relative "mertz/key"
require_relative "mertz/chord_finder"
require_relative "mertz/fretboard"
require_relative "mertz/voice_leading"
require_relative "mertz/cheapest_path"
require_relative "mertz/rule_of_the_octave"
require_relative "mertz/blender"
require_relative "mertz/score_writer"
require_relative "mertz/chord_filler"
require_relative "mertz/bass_writer"
require_relative "mertz/key_advisor"
require_relative "mertz/thinner"
require_relative "mertz/arranging"
require_relative "mertz/listening"
require_relative "mertz/source"
require_relative "mertz/maker"
