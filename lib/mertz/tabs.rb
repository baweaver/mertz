# typed: strict
# frozen_string_literal: true

module Mertz
  # A finished tab, and every form it takes.
  #
  #   Tab        the notes, fingers and markings
  #   Kept       how much of the song an arrangement has
  #   Text, Page, Engraver, Data, Synth
  #              a tab as text, PDF, MusicXML, JSON and sound
  #   Performance, Pace
  #              how loud and when each note sounds if a guitarist plays it
  #   Export     writes a tab to a file of any of those kinds
  #   Contour    tabs of the same music next to each other, as a picture
  #   LeftHand, Signs, Holding, Hairpins
  #              what a page says about positions, meters and tempos, how long to hold a note, and where it gets louder
  #   Pen, Lettering
  #              the signs of notation in a PDF, and which letters it has
  #   Reader     reads the text tab that people type
  #   NoteValue  lengths that notation has a symbol for
  module Tabs
  end
end

require_relative "tabs/kept"
require_relative "tabs/tab"
require_relative "tabs/note_value"
require_relative "tabs/engraver"
require_relative "tabs/text"
require_relative "tabs/data"
require_relative "tabs/lettering"
require_relative "tabs/pen"
require_relative "tabs/left_hand"
require_relative "tabs/signs"
require_relative "tabs/holding"
require_relative "tabs/arcs"
require_relative "tabs/beams"
require_relative "tabs/hairpins"
require_relative "tabs/page"
require_relative "tabs/page/system"
require_relative "tabs/reader"
require_relative "tabs/performance"
require_relative "tabs/pace"
require_relative "tabs/synth"
require_relative "tabs/export"
require_relative "tabs/contour"
