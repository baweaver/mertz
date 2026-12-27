# typed: false
# frozen_string_literal: true

module Mertz
  module Harmonizing
    RSpec.describe BassWriter do
      it "leaves a line alone when it states its own bass" do
        cello = score(
          [
            ("G2 D3 B3 A3 B3 D3 B3 D3 " * 2)
              .split
              .map { |name| "#{name}:1/4" }
              .join(" ")
          ],
          fifths: 1
        )
        expect(BassWriter.new(cello).notes.map(&:reason)).to eq(["the line states its own bass"])
      end

      it "puts the roots under a high line" do
        tune = score(["E4:1 G4:1 C5:1 G4:1"], ["D4:1 G4:1 B4:1 G4:1"], ["C4:1 E4:1 G4:1 C5:1"])
        found = BassWriter.new(tune).notes.map { |note| note.pitch.to_s[0] }
        expect([found.first, found.last]).to eq(%w[C C])
      end
    end
  end
end
