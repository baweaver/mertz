# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    # Hears music that isn't one instrument at one speed, such as an orchestra.
    #
    #   Ear       what starts and sounds in each frame, quiet notes too
    #   Pulse     the shortest steady step, and where it changes
    #   Meters    how many steps each section has in a measure
    #   Barlines  where each measure starts, though the pulse may slip
    #   MeterJudge  which meter fits a section best
    #   Grid      steps as measures, ticks and tempos
    #   Strikes   the notes on those steps, and the flourishes between them
    #   Repeats   measures that are alike, which vouch for each other
    #   RhythmBook  the few rhythms that a piece is made of
    #   Passages  the notes after that
    #   Melody    which of the notes are the tune
    #   Loudness  how loud each measure is, as dynamics
    #   Alignment finds the same place in two recordings, by their harmony
    #   Second    another recording of the same song, to confirm what was heard
    #   Reading   all of it, as a song with the tune in a part of its own
    #   Performance  a MIDI file that somebody played in, as if it was heard
    #   Witness   whether something in a tab is in the recording
    #   Mender    puts right what sounds wrong in a tab, from the recording
    #   Likeness  how much of the recording a tab carries
    #   Noise     how much of a tab isn't in the recording
    #   Contrast  what is different all through a tab
    module Sections
    end
  end
end

require_relative "sections/ear"
require_relative "sections/pulse"
require_relative "sections/barlines"
require_relative "sections/meters"
require_relative "sections/meter_judge"
require_relative "sections/grid"
require_relative "sections/strikes"
require_relative "sections/repeats"
require_relative "sections/hearings"
require_relative "sections/rhythm_book"
require_relative "sections/passages"
require_relative "sections/melody"
require_relative "sections/loudness"
require_relative "sections/alignment"
require_relative "sections/second"
require_relative "sections/reading"
require_relative "sections/performance"
require_relative "sections/witness"
require_relative "sections/mender"
require_relative "sections/likeness"
require_relative "sections/contrast"
require_relative "sections/noise"
