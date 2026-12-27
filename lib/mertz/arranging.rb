# typed: strict
# frozen_string_literal: true

module Mertz
  # Reduces a voice-and-piano score to one guitar part and works out how to play it.
  #
  #   Midi       reads and writes MIDI, and snaps notes to a grid
  #   Hand       what a left hand can hold, and what it costs to get there
  #   Solver     picks the cheapest path of fingerings through a piece
  #   Converter  MIDI in, fingered Tab out
  #   Engraver, TextTab, TabPage, Synth
  #              a Tab as MusicXML, text, PDF and sound
  #   Export     writes a Tab to a file of any of those kinds
  #   Audit      finds awkward or impossible measures in a finished tab
  #   Proofreader
  #              finds notes in a MIDI file that are likely to be wrong
  #   TabReader  reads the text tab that people type
  #   Reduction  the voice, bass and harmony taken from the score
  #   Rules      harmony corrections, open basses, clashes and a closing bell
  #   Solo       a tune over a bass that rings
  #   Patterns   arpeggios and scales, which a hand plays without thinking of each note
  #   Plucking   which finger of the plucking hand plays each note
  #   Learning   how much there is to learn in a tab
  #   Levels     the same tab for easy, middling and advanced players
  #   Lament     a heavier bass, fuller chords and rising arpeggios
  #   Arranger   runs all of it for one song
  #   Piano      a piano piece as a solo, following a plan
  #
  # Times are in ticks, 48 to a quarter note, and pitches are MIDI numbers.
  # Strings count from 0, the low E.
  module Arranging
    extend T::Sig

    # A note as its start, stop and pitch.
    Span = T.type_alias { [Integer, Integer, Integer] }
    # A note as its start and pitch, which is enough to tell it from the others.
    Strike = T.type_alias { [Integer, Integer] }

    BEAT = 48
    BAR = T.let(4 * BEAT, Integer)
    HALF = T.let(2 * BEAT, Integer)
    EIGHTH = T.let(BEAT / 2, Integer)

    SHARPS = T.let(%w[C C# D D# E F F# G G# A A# B].freeze, T::Array[String])
    FLATS = T.let(%w[C Db D Eb E F Gb G Ab A Bb B].freeze, T::Array[String])

    # The open strings.
    LOW_E = 40
    OPEN_A = 45
    OPEN_D = 50
    OPEN_G = 55
    OPEN_B = 59
    HIGH_E = 64

    HIGHEST_PITCH = 127
    SEMITONE = 1
    MINOR_NINTH = T.let(OCTAVE + SEMITONE, Integer)

    # Going up a semitone adds seven sharps.
    FIFTHS_IN_SEMITONE = 7
    MOST_FLATS = 5

    module_function

    # A key signature that follows the music, with at most five flats. It counts sharps,
    # or minus flats.
    sig { params(fifths: Integer, by: Integer).returns(Integer) }
    def transposed_key(fifths, by:)
      return fifths if by.zero?

      (fifths + FIFTHS_IN_SEMITONE * by + MOST_FLATS) % OCTAVE - MOST_FLATS
    end

    sig { params(pitch: Integer).returns(String) }
    def note_name(pitch) = "#{SHARPS[pitch % OCTAVE]}#{pitch / OCTAVE - 1}"

    # Ruby's sort_by may reorder ties. Fingerings often tie, so ties keep their order.
    sig do
      type_parameters(:Item)
        .params(
          items: T::Array[T.type_parameter(:Item)],
          cost: T.proc.params(item: T.type_parameter(:Item)).returns(T.untyped)
        )
        .returns(T::Array[T.type_parameter(:Item)])
    end
    def stable_sort_by(items, &cost)
      items.each_with_index.sort_by { |item, index| [cost.call(item), index] }.map(&:first)
    end

    # The octave of a pitch, between two limits, that lies closest to a target.
    sig do
      params(
        pitch: Integer,
        target: T.any(Integer, Float),
        low: Integer,
        high: Integer
      )
        .returns(T.nilable(Integer))
    end
    def nearest(pitch, target:, low:, high:)
      octaves = (low..high).select { |choice| choice % OCTAVE == pitch % OCTAVE }
      octaves.min_by { |octave| (octave - target).abs }
    end

    # Semitone and minor ninth: the intervals that grind.
    sig { params(first: Integer, second: Integer).returns(T::Boolean) }
    def grinds?(first, second) = [SEMITONE, MINOR_NINTH].include?((first - second).abs)

    # Whether two notes would be a semitone apart if they were in the same octave.
    sig { params(first: Integer, second: Integer).returns(T::Boolean) }
    def semitone_apart?(first, second)
      [SEMITONE, OCTAVE - SEMITONE].include?((first - second) % OCTAVE)
    end
  end
end

require_relative "arranging/tempos"
require_relative "arranging/clock"
require_relative "arranging/measure"
require_relative "arranging/dynamics"
require_relative "arranging/midi"
require_relative "arranging/hand"
require_relative "arranging/solver"
require_relative "arranging/tab"
require_relative "arranging/patterns"
require_relative "arranging/plucking"
require_relative "arranging/chord_changes"
require_relative "arranging/learning"
require_relative "arranging/grade"
require_relative "arranging/note_value"
require_relative "arranging/engraver"
require_relative "arranging/text_tab"
require_relative "arranging/converter"
require_relative "arranging/climax"
require_relative "arranging/height"
require_relative "arranging/simplifier"
require_relative "arranging/natural"
require_relative "arranging/abrsm"
require_relative "arranging/levels"
require_relative "arranging/steady"
require_relative "arranging/spikes"
require_relative "arranging/tremolo"
require_relative "arranging/harmonics"
require_relative "arranging/finish"
require_relative "arranging/practice"
require_relative "arranging/insights"
require_relative "arranging/tab_data"
require_relative "arranging/segments"
require_relative "arranging/statistics"
require_relative "arranging/breaths"
require_relative "arranging/lead_voice"
require_relative "arranging/shortest_list"
require_relative "arranging/refrain"
require_relative "arranging/inner_lines"
require_relative "arranging/flow"
require_relative "arranging/drones"
require_relative "arranging/pedals"
require_relative "arranging/found_tune"
require_relative "arranging/trills"
require_relative "arranging/character"
require_relative "arranging/solo/voices"
require_relative "arranging/solo/octaves"
require_relative "arranging/solo/reach"
require_relative "arranging/solo/sustained"
require_relative "arranging/solo/registers"
require_relative "arranging/solo/support"
require_relative "arranging/solo/attempt"
require_relative "arranging/solo/duet"
require_relative "arranging/solo/reducer"
require_relative "arranging/tab_page"
require_relative "arranging/synth"
require_relative "arranging/export"
require_relative "arranging/audit"
require_relative "arranging/tab_reader"
require_relative "arranging/score_song"
require_relative "arranging/differences"
require_relative "arranging/proofreader"
require_relative "arranging/reduction"
require_relative "arranging/rules"
require_relative "arranging/lament"
require_relative "arranging/arranger"
require_relative "arranging/piano/plan"
require_relative "arranging/piano/two_hands"
require_relative "arranging/piano/plan_draft"
require_relative "arranging/piano/voicer"
require_relative "arranging/piano/easiest_way"
require_relative "arranging/piano/arranger"
require_relative "arranging/oddities"
require_relative "arranging/heuristics"
require_relative "arranging/musicality"
require_relative "arranging/contour"
require_relative "arranging/demand"
require_relative "arranging/smoothing"
