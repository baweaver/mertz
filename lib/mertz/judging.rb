# typed: strict
# frozen_string_literal: true

module Mertz
  # Looks for what is wrong with a tab or a song.
  #
  #   Musicality   how much a tab sounds like music that somebody wrote
  #   Life         whether music lives, by its phrases and as a whole
  #   Heuristics   what others found out about that, as numbers
  #   Oddities     places in a tab that sound like a mistake
  #   Audit        measures that are awkward or impossible to play
  #   Proofreader  notes in a MIDI file that are likely to be wrong
  #   Differences  where two versions of a line disagree
  module Judging
  end
end

require_relative "judging/audit"
require_relative "judging/differences"
require_relative "judging/proofreader"
require_relative "judging/oddities"
require_relative "judging/heuristics"
require_relative "judging/life"
require_relative "judging/musicality"
