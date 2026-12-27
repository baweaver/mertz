# typed: strict
# frozen_string_literal: true

# What everything in Mertz counts in. Times are in ticks, 48 to a quarter note, and pitches are
# MIDI numbers.
module Mertz
  BEAT = 48
  BAR = T.let(4 * BEAT, Integer)
  HALF = T.let(2 * BEAT, Integer)
  EIGHTH = T.let(BEAT / 2, Integer)

  OCTAVE = 12
  SEMITONE = 1
  MINOR_NINTH = T.let(OCTAVE + SEMITONE, Integer)

  # A note as its start, stop and pitch.
  Span = T.type_alias { [Integer, Integer, Integer] }

  # A note as its start and pitch, which is enough to tell it from the others.
  Strike = T.type_alias { [Integer, Integer] }
end
