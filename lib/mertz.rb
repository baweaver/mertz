# typed: strict
# frozen_string_literal: true

require "sorbet-runtime"

# Guitar tab from any music.
#
#   Source       music from a file, a recording or a web address
#   Maker        a guitar tab from that
#   CLI          the mertz command
#
#   Theory       notes, scales, chords and keys
#   Scores       scores in MusicXML
#   Songs        music as notes in time
#   Voices       which notes of a song sing as one
#   Guitar       the instrument, and the hands that play it
#   Tabs         a finished tab, and every form it takes
#
#   Harmonizing  finds the harmony of a score, and adds to it
#   Listening    turns a recording into a song
#   Scanning     reads printed music
#   Arranging    turns a song into a tab
#   Grading      how hard music is
#   Judging      what is wrong with a tab or a song
#   Teaching     helps a player learn a tab
#
#   Common       what all of these share
module Mertz
  extend T::Sig

  class Error < StandardError
  end

  DATA = T.let(File.expand_path("../data", __dir__), String)
end

require_relative "mertz/version"
require_relative "mertz/units"
require_relative "mertz/common"
require_relative "mertz/theory"
require_relative "mertz/scores"
require_relative "mertz/songs"
require_relative "mertz/guitar"
require_relative "mertz/harmonizing"
require_relative "mertz/voices"
require_relative "mertz/tabs"
require_relative "mertz/grading"
require_relative "mertz/judging"
require_relative "mertz/teaching"
require_relative "mertz/arranging"
require_relative "mertz/listening"
require_relative "mertz/scanning"
require_relative "mertz/source"
require_relative "mertz/maker"
