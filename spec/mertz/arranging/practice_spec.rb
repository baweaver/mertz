# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    RSpec.describe Practice do
      # Two easy measures, and a third with a change of chord on every beat.
      let(:tab) do
        chords = [[43, 59, 67], [45, 60, 64], [48, 64, 67], [41, 57, 65]]
        easy = [0, 1].map { |measure| [measure * BAR, (measure + 1) * BAR, 64 + measure] }
        hard = chords.each_with_index.flat_map { |pitches, beat|
          start = 2 * BAR + beat * BEAT
          pitches.map { |pitch| [start, start + BEAT, pitch] }
        }
        tab_of(easy + hard, octaves: false)
      end

      let(:practice) { Practice.new(tab) }
      let(:words) { practice.call.markings.cues.map(&:words) }

      it "starts with the hardest measure" do
        expect(practice.hardest.first.number).to eq(3)
      end

      it "takes a hard measure apart, the easiest measures first" do
        expect(words.last(3)).to eq(["m. 3, plucking", "m. 3, chords", "m. 3, slowly"])
      end

      it "plucks on open strings, and more slowly" do
        sheet = practice.call
        start = sheet.markings.cues.find { |cue| cue.words == "m. 3, plucking" }.tick
        steps = sheet.steps.select { |step| step.tick >= start && step.tick < start + 2 * BAR }
        expect(steps.size).to eq(8)
        expect(steps.flat_map { |step| step.shape.frets }).to be_empty
        expect(sheet.clock.bpm_at(start)).to be_within(0.01).of(0.6 * tab.clock.bpm_at(2 * BAR))
      end

      it "can be printed and read back" do
        sheet = practice.call
        expect(sheet.measures.map(&:number)).to eq((1..sheet.measures.size).to_a)
        expect(printed_measures(sheet).size).to eq(sheet.measures.size)
        expect(Export.contents(sheet, kind: ".pdf")).to start_with("%PDF")
      end

      it "practices a measure that comes back only once" do
        twice = tab_of([[0, BAR, 64], [BAR, 2 * BAR, 64]])
        expect(Practice.new(twice).hardest.size).to eq(1)
      end
    end

    RSpec.describe TabData do
      it "has everything that a page needs to draw and play a tab" do
        tab = tab_of([[0, 96, 45], [0, 48, 64], [48, 96, 65]])
        data = JSON.parse(Export.contents(tab, kind: ".json"), symbolize_names: true)
        expect(data).to include(title: "study", beat: BEAT, tuning: tab.tuning)
        expect(data[:steps].map { |step| step[:at] }).to eq([0, 48])
        expect(data[:effort]).to include(notes: 3, highest: 1, musicality: {})
        expect(data[:effort][:bars].size).to eq(data[:measures].size)
        expect(data[:steps].first[:notes].first).to include(string: 1, fret: 0, stop: 96, pluck: "p")
      end
    end
  end
end
