# typed: strict
# frozen_string_literal: true

module Mertz
  # Reads printed music from pictures and PDFs.
  #
  # Two small neural networks do the looking, copista-28m by KobiMusic. The rest is arithmetic: which staff and bar a
  # sign is in, and which rhythm adds up. It follows KobiMusic's copisteria, https://github.com/kobimusic/copisteria.
  #
  #   Page         a page as a picture, at the size that a model wants
  #   Files        the models, from the web
  #   Weighing     what a model says, as odds
  #   Finder       every sign on a page, from the first model
  #   Mark         one of those signs
  #   Merging      several readings of one sign made into one
  #   Vocabulary   the names of the signs, and what the models know about them
  #   Staves       the staves of a page, from its bars
  #   Bars         where the barlines of a system are
  #   Systems      which staves are played together
  #   Layout       all of that, and the staff and bar of every sign
  #   Tokens       what the second model gets to see of each sign
  #   Weigher      what each sign means between the others, from the second model
  #   Reading      what it said about one sign
  #   Contents     what is in one bar of a staff
  #   Accidentals  how far they reach
  #   Voices       which notes follow each other
  #   Rhythm       lengths that add up
  #   Meter        the meter that fits the bars best
  #   Ties         which notes are held over
  #   Measure      a bar on all staves
  #   FalseLines   barlines that the music says are none
  #   Assembly     the bars of all pages in a row
  #   Engraving    all of it as MusicXML
  #   Scanner      from a file to a score
  module Scanning
  end
end

require_relative "scanning/files"
require_relative "scanning/page"
require_relative "scanning/vocabulary"
require_relative "scanning/mark"
require_relative "scanning/merging"
require_relative "scanning/weighing"
require_relative "scanning/finder"
require_relative "scanning/staff"
require_relative "scanning/staves"
require_relative "scanning/bars"
require_relative "scanning/systems"
require_relative "scanning/layout"
require_relative "scanning/reading"
require_relative "scanning/tokens"
require_relative "scanning/weigher"
require_relative "scanning/event"
require_relative "scanning/accidentals"
require_relative "scanning/contents"
require_relative "scanning/rhythm"
require_relative "scanning/voices"
require_relative "scanning/meter"
require_relative "scanning/ties"
require_relative "scanning/measure"
require_relative "scanning/false_lines"
require_relative "scanning/engraving"
require_relative "scanning/scanner"
require_relative "scanning/assembly"
