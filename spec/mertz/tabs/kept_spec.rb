# typed: false
# frozen_string_literal: true

module Mertz
  module Tabs
    RSpec.describe Kept do
      let(:song) { blank_song.with(tracks: [[[0, 48, 60], [0, 48, 72], [48, 96, 67], [96, 144, 64]]]) }

      def kept(*notes) = described_class.of(tab_of(notes, octaves: false), song:)

      it "counts what is there, and what of it is in another octave" do
        expect(kept([0, 48, 60], [0, 48, 72], [48, 96, 67], [96, 144, 64]).to_s).to eq("4 of 4 notes")
        expect(kept([0, 48, 60], [48, 96, 55]).to_s).to eq("2 of 4 notes, 1 of them in another octave")
      end

      it "counts a note once, though the tab has more octaves of it" do
        expect(kept([48, 96, 55], [48, 96, 67]).notes).to eq(1)
      end

      it "finds the notes of a chord that was rolled out" do
        expect(kept([48, 96, 60], [48, 96, 67]).notes).to eq(1)
        expect(kept([4, 48, 60]).notes).to eq(1)
      end
    end
  end
end
