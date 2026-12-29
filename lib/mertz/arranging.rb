# typed: strict
# frozen_string_literal: true

module Mertz
  # Turns a song into a tab for guitar. Notes may go or change octave.
  #
  #   Converter    fingers a song as it is written
  #   AsWritten    puts the notes back that changed octave for the hand's sake
  #   Height       where music that is played as written would fit better
  #   Solo         a tune over a bass that rings
  #   Piano        a piano piece, following a plan
  #   Comparison   which of those carries the tune, and can be played
  #   Simplifying  easier versions of a tab
  #   Finishing    tremolo, harmonics and steady fingerings
  module Arranging
    # How hard a tab may be: a number from 1 to 10, or one of the two words.
    Difficulty = T.type_alias { T.any(Integer, Symbol) }

    # As much of the music as hands can play, and no limit at all.
    PLAYABLE = :playable
    FULL = :full
    DIFFICULTY_WORDS = T.let([PLAYABLE, FULL].freeze, T::Array[Symbol])
  end
end

require_relative "arranging/converter"
require_relative "arranging/simplifying"
require_relative "arranging/finishing"
require_relative "arranging/solo"
require_relative "arranging/piano"
require_relative "arranging/comparison"
require_relative "arranging/height"
require_relative "arranging/as_written"
