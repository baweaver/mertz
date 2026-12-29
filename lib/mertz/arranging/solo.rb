# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    # A tune over a bass that rings.
    #
    #   Reducer    all of it, in the best key
    #   Attempt    one try, in one key
    #   Division   tells the tune from what accompanies it
    #   Melody     what the tune has at a moment
    #   Octaves    which octave each part of the tune goes to
    #   Bells      what goes on high over the tune
    #   Places     the same for what lies under it, all together
    #   Support    the bass, and the notes between it and the tune
    #   Sustained  chords that ring where they were struck again
    #   Reach      whether one hand can hold two notes
    #   Duet       the same music for two guitars
    module Solo
    end
  end
end

require_relative "solo/division"
require_relative "solo/melody"
require_relative "solo/octaves"

require_relative "solo/reach"
require_relative "solo/bells"
require_relative "solo/sustained"
require_relative "solo/places"
require_relative "solo/support"
require_relative "solo/attempt"
require_relative "solo/duet"
require_relative "solo/reducer"
