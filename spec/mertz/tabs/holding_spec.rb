# typed: false
# frozen_string_literal: true

module Mertz
  module Tabs
    RSpec.describe Holding do
      def holding(notes, lead: {})
        tab = tab_of(notes)
        Holding.new(tab.replaced(tab.steps, lead:))
      end

      def times(holds) = holds.map { |hold| [hold.start, hold.stop] }

      it "holds a note of the tune over the next one, and nothing else" do
        notes = [[0, HALF, 45], [0, HALF, 72], [BEAT, HALF, 57], [HALF, BAR, 71]]
        expect(times(holding(notes, lead: {0 => 72, HALF => 71}).holds)).to eq([[0, HALF]])
        expect(holding(notes).holds).to be_empty
      end

      it "holds whatever sounds over a barline into a measure without a note" do
        notes = [[0, 2 * BAR, 60], [2 * BAR, 3 * BAR, 60]]
        expect(times(holding(notes).holds)).to eq([[0, 2 * BAR]])
      end

      it "rests where nothing sounds" do
        found = holding([[BEAT, HALF, 60], [2 * BAR, 3 * BAR, 60]])
        tab = tab_of([[0, 3 * BAR, 60]])
        rests = tab.measures.map { |measure| found.rests(measure) }
        expect(rests).to eq([[[0, BEAT], [HALF, BAR]], [[BAR, 2 * BAR]], []])
      end

      it "takes a short gap between two notes for a way to play them" do
        found = holding([[0, BEAT / 2, 60], [BEAT, BAR, 62]])
        expect(found.rests(tab_of([[0, BAR, 60]]).measures.first)).to be_empty
      end
    end
  end
end
