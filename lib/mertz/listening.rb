# typed: strict
# frozen_string_literal: true

module Mertz
  # Turns a recording into notes.
  #
  #   Recording      the sound, from a file or a web page
  #   Recognizer     how strongly each pitch starts and sounds at each moment, from
  #                  Spotify's basic-pitch model
  #   NoteFinder     the notes in that, without the overtones
  #   BeatFinder     where the beats fall
  #   Phrasing       rolled chords put back together, and notes left to ring
  #   Setup          the gem, model and programs that all this needs
  #   Transcription  all of it, as a song that can become a tab
  #
  # It hears pitches, not strings, and does best on one clean instrument.
  module Listening
  end
end

require_relative "listening/recording"
require_relative "listening/recognizer"
require_relative "listening/fourier"
require_relative "listening/piano"
require_relative "listening/note_finder"
require_relative "listening/beat_finder"
require_relative "listening/phrasing"
require_relative "listening/phrasing"
require_relative "listening/transcription"
require_relative "listening/setup"
require_relative "listening/sections"
