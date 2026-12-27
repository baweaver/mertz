# typed: false
# frozen_string_literal: true

module Mertz
  module Teaching
    RSpec.describe Segments do
      it "finds the part between two that are too hard" do
        leap = [[41, 48, 53], [74, 78, 81]]
        notes = Array.new(20) { |bar|
          next [[bar * BAR, (bar + 1) * BAR, 57]] if (4..15).cover?(bar)

          Array
            .new(16) { |index|
              leap[index % 2].map { |pitch| [bar * BAR + index * 12, bar * BAR + index * 12 + 12, pitch] }
            }
            .flatten(1)
        }
        parts = Segments.new(tab_of(notes.flatten(1), octaves: false)).call
        # The last leap runs into measure 5.
        expect(parts.keys).to eq([6..16])
        expect(parts.values.first.measures.size).to eq(11)
      end
    end
  end
end
