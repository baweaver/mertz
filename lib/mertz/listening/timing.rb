# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    # When things happen in a recording.
    #
    #   Pulse       the shortest steady step, and where it changes
    #   Barlines    where each measure starts, though the pulse may slip
    #   Meters      how many steps each section has in a measure
    #   MeterJudge  which meter fits a section best
    #   Grid        steps as measures, ticks and tempos
    module Timing
    end
  end
end

require_relative "timing/pulse"
require_relative "timing/barlines"
require_relative "timing/meters"
require_relative "timing/meter_judge"
require_relative "timing/grid"
