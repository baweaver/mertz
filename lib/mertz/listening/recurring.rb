# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    # What comes back in a recording, and so vouches for itself.
    #
    #   Passages    the notes after all of this
    #   Repeats     measures that are alike
    #   Hearings    all the times that a measure was heard, put together
    #   RhythmBook  the few rhythms that a piece is made of
    module Recurring
    end
  end
end

require_relative "recurring/repeats"
require_relative "recurring/hearings"
require_relative "recurring/rhythm_book"
require_relative "recurring/passages"
