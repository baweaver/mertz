# typed: false
# frozen_string_literal: true

module Mertz
  module Songs
    RSpec.describe Tempos do
      it "marks a piece that changes tempo, and leaves one that doesn't alone" do
        slow, fast = [0, 44.0], [BAR, 138.0]
        expect(Tempos.sudden([slow, fast])).to eq([slow, fast])
        expect(Tempos.sudden([slow])).to be_empty
      end

      it "marks only what lasts, in a performance that slows down on the way" do
        slowing = [[0, 60.0], [12, 100.0], [24, 56.0], [BAR * 2, 45.0], [BAR * 2 + BEAT, 35.0]]
        expect(Tempos.sudden([*slowing, [BAR * 3, 56.0]])).to eq([[24, 56.0], [BAR * 3, 56.0]])
      end

      it "takes small steps for a gradual change, and marks none of them" do
        steps = Tempos.gradual(start: 0, stop: BAR, from: 44.0, to: 34.0)
        expect([steps.first, steps.last]).to eq([[0, 44.0], [BAR, 34.0]])
        expect(Tempos.sudden(steps)).to eq([[0, 44.0]])
      end
    end

    RSpec.describe "a tab that changes tempo" do
      # Four measures of quarter notes. The last two are fast.
      let(:tab) do
        notes = Array.new(16) { |beat| [beat * BEAT, (beat + 1) * BEAT, 57 + beat % 3] }
        song = Midi::Song.new(
          tracks: [notes],
          tempos: [[0.0, 44.0], [2.0 * BAR, 138.0]],
          meters: [[0, 4, 4]],
          keys: [[0.0, 0]]
        )
        cues = [Tabs::Cue.new(tick: 2 * BAR, words: "Agitato")]
        Arranging::Converter
          .new(song, title: "x")
          .tab(tuning: "standard", markings: Tabs::Markings.new(cues:))
      end

      it "keeps the change in MusicXML and MIDI" do
        in_folder do |folder|
          %w[musicxml mid].each do |format|
            path = File.join(folder, "x.#{format}")
            Tabs::Export.write(tab, path:)
            tempos = Source.open(path).song.tempos
            expect(tempos.map { |tick, bpm| [tick, bpm.round] }).to eq([[0, 44], [2 * BAR, 138]])
          end
        end
      end

      it "prints a marker for each" do
        expect(tab.musicxml.scan(%r{<per-minute>(\d+)<}).flatten).to eq(%w[44 138])
        expect(tab.text).to include("Tempo by bar: 1 44, 3 Agitato 138")
      end

      it "keeps words over a measure where the tune is silent" do
        notes = [[0, BAR, 45], [BAR, 2 * BAR, 69]]
        markings = Tabs::Markings.new(lead: {BAR => 69}, cues: [Tabs::Cue.new(tick: 0, words: "Lento")])
        converter = Arranging::Converter.new(Midi.read(midi_of(notes)), title: "x")
        score = converter.tab(tuning: "standard", markings:).musicxml
        expect(score[/<measure number="1">.*?<\/measure>/m]).to include("Lento")
      end

      it "ignores a tempo that comes after the last note" do
        song = blank_song.with(
          tracks: [[[0, BAR, 60]]],
          tempos: [[0.0, 60.0], [BAR - 0.2, 90.0], [9.0 * BAR, 120.0]]
        )
        tab = Arranging::Converter.new(song, title: "x").tab(tuning: "standard")
        expect(tab.text).not_to include("Tempo by bar")
      end

      it "grades some of its measures" do
        slow, fast = tab.grade(measures: 1..2), tab.grade(measures: 3..4)
        expect(fast.speed).to be > 2 * slow.speed
        expect { tab.grade(measures: 9..12) }.to raise_error(Error, /no notes/)
      end
    end
  end
end
