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

    it "takes the options of a maker and a path in that line" do
      path = Pathname(fixture("minuet.musicxml"))
      tab = Mertz.tab(path, tuning: "drop-d", bpm: 71.0, difficulty: 1)
      expect([tab.result.tuning, tab.clock.tempos.map(&:last).uniq]).to eq(["drop-d", [71.0]])
      expect(tab.level).to be < Mertz.tab(path).level
      expect { Mertz.tab(path, colour: 1) }.to raise_error(ArgumentError, /colour/)
    end
  end

  RSpec.describe Maker, "with piano music" do
    include CLIHelpers

    let(:source) { Source.new(title: "Study", song: Songs::Midi.read(piano(measures: 8))) }
    let(:plan) {
      Arranging::Piano::Plan.parse(
        <<~TEXT
          transpose: 2
          right: [1]
          left: [2, 3]
          sections:
            - {from: 1.1, texture: chords, octave: -1, bpm: 60, bpm_at_end: 90}
            - {from: 3.1, texture: chords, octave: -1, bpm: 120}
        TEXT
      )
    }

    def transpose_of(tab) = tab.result.transpose

    it "makes its tab once" do
      maker = Maker.new(source)
      expect(maker.tab).to equal(maker.tab)
    end

    it "says how far the music was moved, however the tab is made" do
      expect(transpose_of(Maker.new(source, plan:).tab)).to eq(2)
      expect(transpose_of(Maker.new(source, plan:, difficulty: 1).tab)).to eq(2)
      expect(Maker.new(source, plan:).levels.values.map { |tab| transpose_of(tab) }.uniq).to eq([2])
      expect(transpose_of(Maker.new(source, tune: :top, transpose: 3).tab)).to eq(3)
      expect(Maker.new(source, transpose: 3).duet.map { |tab| transpose_of(tab) }).to eq([3, 3])
      expect(transpose_of(Maker.new(source, plan:).tab.excerpt(2..3))).to eq(2)
    end

    it "plays a plan at one tempo if there is one" do
      expect(Maker.new(source, plan:).tab.clock.tempos.size).to be > 2
      expect(Maker.new(source, plan:, bpm: 70.0).tab.clock.tempos).to eq([[0.0, 70.0]])
    end

    it "keeps the sections of a plan where they are when the pickup changes" do
      moved = Maker.new(source, plan:, pickup: 1.0).tab
      starts = [plan, plan.with_pickup(1.0, song: source.song)].map { |one| one.sections.map(&:from) }
      expect(starts).to eq([%w[1.1 3.1], %w[0.1 2.4]])
      expect(moved.measures.first.number).to eq(0)
      expect(moved.clock.tempos.last).to eq(Maker.new(source, plan:).tab.clock.tempos.last)
    end

    it "turns down a pickup that is longer than a measure" do
      expect { Maker.new(source, pickup: 99.0) }.to raise_error(Error, /which has 4 quarter notes/)
    end

    it "has no capo for what it arranges, and no trouble without one" do
      [{plan:}, {tune: :top}, {}].each do |how|
        expect { Maker.new(source, capo: 2, **how).tab }.to raise_error(Error, /--capo only goes with music/)
      end

      expect { Maker.new(source, capo: 2).duet }.to raise_error(Error, /--capo only goes with music/)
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
