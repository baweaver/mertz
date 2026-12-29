# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    # The last touches to a tab.
    #
    #   Finish     all of them, as they were asked for
    #   Steady     the same fingering for the same figure
    #   Jumps      no jump that a hand has no time for
    #   Ringing    an accompaniment that sounds on while its strings are free
    #   Tremolo    long notes, plucked over and over
    #   Harmonics  slow, high notes that ring like a bell
    module Finishing
    end
  end
end

require_relative "finishing/steady"
require_relative "finishing/jumps"
require_relative "finishing/ringing"
require_relative "finishing/tremolo"
require_relative "finishing/harmonics"
require_relative "finishing/finish"
