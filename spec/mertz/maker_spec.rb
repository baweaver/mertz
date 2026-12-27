# typed: false
# frozen_string_literal: true

module Mertz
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
      expect(Mertz.tab(fixture("minuet.musicxml"))).to be_a(Tabs::Tab)
    end
  end

  RSpec.describe Maker, "with a tune to find" do
    # Broken chords over a bass, in E minor, on one track.
    def music(up: 0)
      notes = Array.new(64) { |at|
        pitch = at % 8 == 0 ? [40, 45, 47, 40][at / 16] : [55, 59, 64, 67, 64, 59, 55][at % 8 - 1]
        [at * 24, at * 24 + 24, pitch + up]
      }
      song = Songs::Midi::Song.new(tracks: [notes], tempos: [[0.0, 90.0]], meters: [[0, 4, 4]], keys: [[0.0, 1]])
      Source.new(title: "Study", song:)
    end

    def pitches(source, **) = Maker.new(source, tune: :found, **).levels.fetch(:main).steps.flat_map { |step|
      step.shape.pitches
    }

    it "puts a rolled chord together that comes right after a trill" do
      trill = Array.new(64) { |at| [at * 6, at * 6 + 6, 83 + at % 2] }
      chord = [[384, 392, 40], [384, 392, 47], [392, 404, 76], [392, 576, 56]]
      notes = [*trill, [0, 192, 28], [192, 384, 35], *chord].sort
      song = Songs::Midi::Song.new(tracks: [notes], tempos: [[0.0, 120.0]], meters: [[0, 4, 4]], keys: [[0.0, 4]])
      steps = Maker.new(Source.new(title: "Ending", song:), tune: :found).levels.fetch(:main).steps
      expect(steps.map(&:tick).select { |tick| tick >= 384 }).to(eq([384]))
    end

    it "leaves guitar music as it is, in its own key" do
      written = music.song.notes.map { |note| note.last.to_i }
      expect(pitches(music)).to(eq(written))
      expect(pitches(music, transpose: Arranging::Converter::AUTO)).to(eq(written))
    end

    it "arranges what a guitar can't reach, though it is on one track" do
      low = music(up: -14)
      expect(pitches(low)).to(all(be >= 38))
      expect(pitches(low)).not_to(eq(low.song.notes.map(&:last)))
    end
  end
end
