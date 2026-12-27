# typed: false
# frozen_string_literal: true

module Mertz
  module Voices
    RSpec.describe Strands do
      # A high note and then a low one in every beat, with a note under the high one.
      let(:notes) {
        (0...8).flat_map { |beat|
          at, top = beat * BEAT, 76 + beat % 3
          [[at, at + 12, top - 8], [at, at + 12, top], [at + 12, at + 48, top - 7]]
        }
      }

      # A line that takes the lower note of every second pair, and all of those after.
      let(:places) { (0...8).flat_map { |beat| [beat * 3 + (beat.even? ? 1 : 0), beat * 3 + 2] } }

      it "keeps the tune in the upper strand" do
        tune = described_class.new(notes, places:).call.map { |place| notes[place].last }
        expect(tune).to(eq((0...8).map { |beat| 76 + beat % 3 }))
      end

      it "knows the rest of the figure" do
        strands = described_class.new(notes, places:)
        expect(strands.call.size + strands.figure.size).to(eq(notes.size))
      end

      it "knows it though the line went past a note of it, and leaves out a bass" do
        with_bass = [*notes, [12, 48, 45]].sort_by(&:first)
        line = places.map { |place| with_bass.index(notes[place]) } - [with_bass.index(notes[8])]
        figure = described_class.new(with_bass, places: line).figure.map { |place| with_bass[place] }
        expect(figure).to(include(notes[8]))
        expect(figure).not_to(include([12, 48, 45]))
      end

      it "leaves a slow tune alone, however far it leaps" do
        slow = (0...12).map { |beat| [beat * BEAT, beat * BEAT + BEAT, beat.even? ? 52 : 59] }
        expect(described_class.new(slow, places: (0...12).to_a).call).to(eq((0...12).to_a))
      end

      it "leaves a tune alone that doesn't hop" do
        scale = (0...8).map { |beat| [beat * BEAT, beat * BEAT + BEAT, 60 + beat] }
        strands = described_class.new(scale, places: (0...8).to_a)
        expect([strands.call, strands.figure]).to(eq([(0...8).to_a, []]))
      end
    end
  end
end
