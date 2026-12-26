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

        # An instrument has its tune on top more often than a singer, who has a piano above. So the
        # highest note is worth more, unless a higher one started within a beat and still sounds, and so
        # is every octave above the middle. With both, two recordings agree on as much, and a tune has
        # fewer holes.
        TOP = 2.0
        OCTAVE_UP = 3.0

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
          bonus = loud.zip(heights(spans)).map { |one, height| EAGER + LOUD * one + height.to_f }
          measures = Arranging::Measure.count(grid.meters, finish: grid.finish)
          Arranging::LeadVoice.new(spans, measures:, bonus:).places.map { |index| T.must(sorted[index]) }
        end

        # What each note is worth for where it lies.
        sig { params(spans: T::Array[Arranging::Span]).returns(T::Array[Float]) }
        def self.heights(spans)
          middle = spans.sum(0.0) { |_, _, pitch| pitch } / [spans.size, 1].max
          spans.each_with_index.map { |span, index|
            (top?(spans, index) ? TOP : 0.0) + OCTAVE_UP * (span.last - middle) / OCTAVE
          }
        end

        # spans are in order of time, and then of height.
        sig { params(spans: T::Array[Arranging::Span], index: Integer).returns(T::Boolean) }
        def self.top?(spans, index)
          start, _, pitch = T.must(spans[index])
          return false if T.must(spans[index + 1..]).first&.first == start

          recent = T.must(spans[0...index]).reverse_each.take_while { |from, _, _| from > start - Arranging::BEAT }
          recent.none? { |_, stop, other| other > pitch && stop > start + SHORTEST }
        end
      end
    end
  end
end
