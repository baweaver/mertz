# typed: false
# frozen_string_literal: true

module Mertz
  RSpec.describe Source do
    let(:minuet) { fixture("minuet.musicxml") }

    it "reads a score, with a track for each staff" do
      source = Source.open(minuet)
      expect(source.title).to eq("minuet")
      expect(source.song.tracks.size).to eq(2)
      expect(source.song.notes.size).to eq(Score.new(minuet).notes.size)
      expect(source.song.meters).to eq([[0, 3, 4]])
    end

    it "finds the pickup of a score" do
      full = "C4:1 D4:1 E4:1"
      expect(Arranging::ScoreSong.pickup(score("G4:1", full, beats: 3))).to eq(1.0)
      expect(Arranging::ScoreSong.pickup(score(full, full, beats: 3))).to eq(0.0)
    end

    it "says what it can take" do
      expect { Source.open("nothing") }.to raise_error(Error, /not a file or a web address/)
    end
  end

  RSpec.describe Maker do
    # Every file in the corpus, by what a player would call it.
    def made(name)
      folder = File.expand_path("../../corpus", __dir__)
      maker = Maker.new(Source.open(File.join(folder, "#{name}.mid")))
      [maker.tab, maker.draft]
    end

    it "plays guitar music as it is written, an octave down if it is stored high" do
      tab, draft = made("greensleaves")
      expect([draft, tab.result.transpose, tab.level]).to eq([nil, -OCTAVE, 2])
    end

    it "arranges piano music, and says how" do
      tab, draft = made("satie-gymnopedie-1")
      expect(draft).to include("sections:")
      expect(tab.level).to be <= 3
    end

    it "arranges keyboard music that lies too high" do
      maker = Maker.new(Source.open(fixture("minuet.musicxml")))
      expect(maker.tab.level).to be <= 3
      expect(maker.draft).not_to be_nil
    end

    it "makes a tab in one line of Ruby" do
      expect(Mertz.tab(fixture("minuet.musicxml"))).to be_a(Arranging::Tab)
    end
  end
end
