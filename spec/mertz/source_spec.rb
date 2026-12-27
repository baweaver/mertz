# typed: false
# frozen_string_literal: true

module Mertz
  RSpec.describe Source do
    let(:minuet) { fixture("minuet.musicxml") }

    it "reads a score, with a track for each staff" do
      source = Source.open(minuet)
      expect(source.title).to eq("minuet")
      expect(source.song.tracks.size).to eq(2)
      expect(source.song.notes.size).to eq(Scores::Score.new(minuet).notes.size)
      expect(source.song.meters).to eq([[0, 3, 4]])
    end

    it "finds the pickup of a score" do
      full = "C4:1 D4:1 E4:1"
      expect(Songs::FromScore.pickup(score("G4:1", full, beats: 3))).to eq(1.0)
      expect(Songs::FromScore.pickup(score(full, full, beats: 3))).to eq(0.0)
    end

    it "says what it can take" do
      expect { Source.open("nothing") }.to raise_error(Error, /not a file or a web address/)
    end
  end
end
