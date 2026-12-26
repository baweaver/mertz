# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Sections
      # Which of the notes that were heard are the tune. LeadVoice finds it, and here it also knows
      # how loud they were.
      class Melody
        extend T::Sig

        # What it is worth to be louder than most, for each standard deviation. A second recording of
        # the same song has the same tune most often this way.
        LOUD = 2.0

        # An instrument plays more of the time than a singer sings, so each note is worth this much
        # more.
        EAGER = 1.0

        # In ticks: the least that a note lasts.
        SHORTEST = 6

        sig { params(notes: T::Array[Struck], grid: Grid).returns(T::Array[Struck]) }
        def self.in(notes, grid:)
          sorted = notes.sort_by { |note| [grid.tick_of(note.at), note.pitch] }
          spans = sorted.map { |note|
            start = grid.tick_of(note.at)
            [start, [grid.tick_of(note.stop), start + SHORTEST].max, note.pitch]
          }
          loud = Arranging::Statistics.standard(sorted.map { |note| note.onset + note.loudness })
          bonus = loud.map { |one| EAGER + LOUD * one }
          measures = Arranging::Measure.count(grid.meters, finish: grid.finish)
          Arranging::LeadVoice.new(spans, measures:, bonus:).places.map { |index| T.must(sorted[index]) }
        end
      end
    end
  end
end
