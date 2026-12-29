# typed: strict
# frozen_string_literal: true

module Mertz
  # Turns a recording into notes.
  #
  #   Recording      the sound, from a file or a web page
  #   Setup          the gem, models and programs that all this needs
  #   Download       a model, from the web
  #   Recognizer     how strongly each pitch starts and sounds at each moment, from
  #                  Spotify's basic-pitch model
  #   Piano          the notes of a piano, from the model Transkun
  #   Fourier        how much of each frequency is in a sound
  #
  # One instrument, or a few:
  #
  #   Listener       which model hears it better
  #   Transcription  all of it, as a song that can become a tab
  #   NoteFinder     the notes, without the overtones
  #   BeatFinder     where the beats fall
  #   Phrasing       rolled chords put back together, and notes left to ring
  #
  # Everything else, such as an orchestra:
  #
  #   Sections       all of it, each section at its own speed
  #   Timing         the pulse, the barlines and the meter
  #   Recurring      what comes back, which vouches for itself
  #   Checking       a tab against the recording it was made of
  module Listening
  end
end

require_relative "listening/recording"
require_relative "listening/download"
require_relative "listening/recognizer"
require_relative "listening/fourier"
require_relative "listening/piano"
require_relative "listening/note_finder"
require_relative "listening/beat_finder"
require_relative "listening/phrasing"
require_relative "listening/transcription"
require_relative "listening/listener"
require_relative "listening/setup"
require_relative "listening/timing"
require_relative "listening/sections"
require_relative "listening/recurring"
require_relative "listening/checking"
