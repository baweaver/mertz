# typed: false
# frozen_string_literal: true

module Mertz
  module Tabs
    RSpec.describe Data do
      it "says which version of Mertz made the tab, as the MusicXML and the PDF do" do
        tab = tab_of([[0, 96, 45]])

        expect(described_class.new(tab).to_h.fetch(:mertz)).to(eq(VERSION))
        expect(Export.contents(tab, kind: ".musicxml")).to(include("<software>Mertz #{VERSION}</software>"))
        expect(Export.contents(tab, kind: ".pdf")).to(include("/Creator"))
      end

      it "has everything that a page needs to draw and play a tab" do
        tab = tab_of([[0, 96, 45], [0, 48, 64], [48, 96, 65]])
        data = JSON.parse(Export.contents(tab, kind: ".json"), symbolize_names: true)
        expect(data).to include(title: "study", beat: BEAT, tuning: tab.tuning)
        expect(data[:steps].map { |step| step[:at] }).to eq([0, 48])
        expect(data[:effort]).to include(notes: 3, highest: 1, musicality: {})
        expect(data[:effort][:bars].size).to eq(data[:measures].size)
        expect(data[:steps].first[:notes].first).to include(string: 1, fret: 0, stop: 96, pluck: "p")
      end

      it "says where the left hand has the most to do" do
        far = [[46, 58, 62], [54, 66, 70]]
        notes = Array.new(48) { |at| far[at % 2].map { |pitch| [at * BEAT / 8, (at + 1) * BEAT / 8, pitch] } }
        effort = described_class.new(tab_of(notes.flatten(1), octaves: false)).effort
        expect(effort[:busiest]).to(match(measures: [1, 2], grips: be > 1.0, moves: be >= 0, over: true))
        expect(effort[:hurried]).to(be_positive)
        expect(described_class.new(tab_of([[0, 96, 45]])).effort).to(include(busiest: nil, hurried: 0))
      end

      it "doesn't round a grade up to the next one" do
        allow(Grading::Abrsm).to receive(:estimate).and_return(8.48)
        data = described_class.new(tab_of([[0, 96, 45]])).to_h
        expect([data[:grade], data[:effort][:grade]]).to all(be < Grading::Abrsm::GRADES.end + 0.5)
      end
    end
  end
end
