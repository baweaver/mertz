# typed: strict
# frozen_string_literal: true

module Mertz
  # Notes, scales, chords and keys, with their spelling.
  #
  #   Interval, Pitch, PitchClass, Scale, Chord, Key
  #                    the words of music
  #   Semitones        pitches as MIDI numbers, where spelling doesn't count
  #   VoiceLeading     how far voices travel, and where they run in parallel
  #   RuleOfTheOctave  a chord for every step of a bass scale
  module Theory
  end
end

require_relative "theory/interval"
require_relative "theory/pitch"
require_relative "theory/pitch_class"
require_relative "theory/scale"
require_relative "theory/chord"
require_relative "theory/key"
require_relative "theory/semitones"
require_relative "theory/voice_leading"
require_relative "theory/rule_of_the_octave"
