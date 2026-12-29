# typed: strict
# frozen_string_literal: true

module Mertz
  # Music as notes in time, before anyone plays it on a guitar.
  #
  #   Midi       reads and writes MIDI, and has the Song that everything else works on
  #   Measure    where the measures are
  #   Grids      where the beats are, and whether they are in triplets
  #   Tempos     how fast it goes, and where that changes
  #   Clock      ticks as seconds
  #   Dynamics   how loud it is
  #   Loudness   the same at any moment, with crescendos and diminuendos
  #   Character  whether it is bright, mellow, somber or stormy
  #   Player     who plays a track, by what the file says
  #   FromScore  a score as a song
  #   Upbeat     the pickup of a file that does not say it has one
  module Songs
  end
end

require_relative "songs/tempos"
require_relative "songs/tempo_words"
require_relative "songs/clock"
require_relative "songs/measure"
require_relative "songs/dynamics"
require_relative "songs/loudness"
require_relative "songs/player"
require_relative "songs/midi"
require_relative "songs/grids"
require_relative "songs/character"
require_relative "songs/from_score"
require_relative "songs/upbeat"
