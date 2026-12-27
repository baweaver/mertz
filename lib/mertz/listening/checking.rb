# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    # Holds a tab against the recording it was made of.
    #
    #   Witness    whether something in a tab is in the recording
    #   Mender     puts right what sounds wrong in a tab
    #   Likeness   how much of the recording a tab carries
    #   Noise      how much of a tab isn't in the recording
    #   Contrast   what is different all through a tab
    #   Alignment  the same place in two recordings, by their harmony
    #   Second     another recording of the same song, to confirm what was heard
    module Checking
    end
  end
end

require_relative "checking/alignment"
require_relative "checking/second"
require_relative "checking/witness"
require_relative "checking/mender"
require_relative "checking/likeness"
require_relative "checking/contrast"
require_relative "checking/noise"
