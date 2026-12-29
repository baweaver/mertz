# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    # A piano piece as a solo, following a plan.
    #
    #   Arranger    all of it
    #   Plan        what a person wants: sections, tempos and highlights
    #   PlanDraft   a plan to start from
    #   SteadyOctaves  the octave of each section, so that the tune isn't torn
    #   Hands       which tracks are the right hand and which the left
    #   TwoHands    what each hand of the pianist plays
    #   Voicer      ways to play a moment on the guitar
    #   EasiestWay  the easiest of those for the whole piece
    module Piano
    end
  end
end

require_relative "piano/plan"
require_relative "piano/hands"
require_relative "piano/two_hands"
require_relative "piano/steady_octaves"
require_relative "piano/plan_draft"
require_relative "piano/seal"
require_relative "piano/voicer"
require_relative "piano/easiest_way"
require_relative "piano/arranger"
