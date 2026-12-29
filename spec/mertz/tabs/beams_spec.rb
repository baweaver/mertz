# typed: false
# frozen_string_literal: true

module Mertz
  module Tabs
    RSpec.describe Beams do
      # The lines of a beat with notes of these lengths, as where each starts and ends.
      def lines(*lengths)
        stems = lengths.each_with_index.map { |length, index|
          Beams::Stem.new(x: 10.0 * index, value: NoteValue.nearest(length))
        }
        pen = Pen.new
        pen.new_page
        drawn = []
        allow(pen).to(receive(:line)) { |from:, to:, **| drawn << [from, to] }
        described_class.new(stems, foot: 100.0).draw(pen)
        drawn
      end

      it "joins the notes of a beat, and gives a short one alone a stub" do
        across = -> (found) { found.select { |from, to| from.last == to.last } }
        expect(across.(lines(EIGHTH, EIGHTH)).size).to(eq(1))
        expect(across.(lines(36, 12))).to(include([[0.0, 100.0], [10.0, 100.0]], [[10.0, 103.0], [6.0, 103.0]]))
      end

      it "draws a half note with a shorter stem, and a whole note without" do
        expect(lines(2 * BEAT)).to(eq([[[0.0, 107.0], [0.0, 100.0]]]))
        expect(lines(BAR)).to(be_empty)
      end
    end
  end
end
