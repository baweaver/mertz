# typed: false
# frozen_string_literal: true

module Mertz
  module Tabs
    RSpec.describe Data do
      it "has everything that a page needs to draw and play a tab" do
        tab = tab_of([[0, 96, 45], [0, 48, 64], [48, 96, 65]])
        data = JSON.parse(Export.contents(tab, kind: ".json"), symbolize_names: true)
        expect(data).to include(title: "study", beat: BEAT, tuning: tab.tuning)
        expect(data[:steps].map { |step| step[:at] }).to eq([0, 48])
        expect(data[:effort]).to include(notes: 3, highest: 1, musicality: {})
        expect(data[:effort][:bars].size).to eq(data[:measures].size)
        expect(data[:steps].first[:notes].first).to include(string: 1, fret: 0, stop: 96, pluck: "p")
      end

      it "doesn't round a grade up to the next one" do
        allow(Grading::Abrsm).to receive(:estimate).and_return(8.48)
        data = described_class.new(tab_of([[0, 96, 45]])).to_h
        expect([data[:grade], data[:effort][:grade]]).to all(be < Arranging::Simplifying::WithinGrade::HARDEST)
      end
    end
  end
end
