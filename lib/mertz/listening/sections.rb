# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    # Hears music that isn't one instrument at one speed, such as an orchestra.
    #
    #   Reading      all of it, as a song with the tune in a part of its own
    #   Ear          what starts and sounds in each frame, quiet notes too
    #   Strikes      the notes on the steps of the pulse, and the flourishes between them
    #   Ornaments    rolled chords and turns, which are quicker than the pulse
    #   Melody       which of the notes are the tune
    #   Loudness     how loud each measure is, as dynamics
    #   Performance  a MIDI file that somebody played in, as if it was heard
    module Sections
    end
  end
end

require_relative "sections/ear"
require_relative "sections/ornaments"
require_relative "sections/strikes"
require_relative "sections/melody"
require_relative "sections/loudness"
require_relative "sections/reading"
require_relative "sections/performance"
