# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    # A song for voice and piano as one guitar part.
    #
    #   Arranger   all of it
    #   Reduction  the voice, bass and harmony taken from the score
    #   Rules      harmony corrections, open basses, clashes and a closing bell
    #   Lament     a heavier bass, fuller chords and rising arpeggios
    module ArtSong
    end
  end
end

require_relative "art_song/reduction"
require_relative "art_song/rules"
require_relative "art_song/lament"
require_relative "art_song/arranger"
