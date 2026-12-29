# typed: false
# frozen_string_literal: true

module Mertz
  module Songs
    RSpec.describe Loudness do
      # Eight measures of 4/4. p is 2 on the scale, mf is 4 and f is 5.
      def loudness(*dynamics, hairpins: [], words: [])
        described_class.new(dynamics, measures: Measure.count([[0, 4, 4]], finish: 8 * BAR), hairpins:, words:)
      end

      def at(loudness, *measures) = measures.map { |measure| loudness.at((measure * BAR).to_i) }

      it "stays at the last printed dynamic, and at mf before the first" do
        expect(at(loudness([BAR, "p"], [3 * BAR, "f"]), 0, 1, 2, 3, 7)).to eq([4, 2, 2, 5, 5])
      end

      it "goes step by step to the dynamic that a hairpin leads to" do
        growing = loudness([0, "p"], [2 * BAR, "f"], hairpins: [[0, "crescendo"], [2 * BAR, "stop"]])
        expect(at(growing, 0, 1, 1.5, 2)).to eq([2, 3.5, 4.25, 5])
      end

      it "takes one step if the hairpin leads nowhere, and comes back with the next" do
        hairpins = [[0, "crescendo"], [BAR, "diminuendo"], [2 * BAR, "stop"]]
        expect(at(loudness([0, "p"], hairpins:), 0, 0.5, 1, 1.5, 2, 5)).to eq([2, 2.5, 3, 2.5, 2, 2])
      end

      it "grows before a sudden p" do
        hairpins = [[0, "crescendo"], [BAR, "stop"]]
        expect(at(loudness([0, "mf"], [BAR, "p"], hairpins:), 0.5, 1)).to eq([4.5, 2])
      end

      it "doesn't climb with every crescendo" do
        hairpins = Array.new(6) { |index| [[index * BAR, "crescendo"], [index * BAR + HALF, "stop"]] }.flatten(1)
        places = Array.new(8 * BAR / BEAT) { |beat| loudness([0, "f"], hairpins:).at(beat * BEAT) }
        expect(places.max).to eq(6)
      end

      it "follows a word until the next dynamic, or for four measures" do
        expect(at(loudness([0, "p"], [2 * BAR, "f"], words: [[0, "poco cresc."]]), 1, 2)).to eq([3.5, 5])
        expect(at(loudness([0, "p"], words: [[0, "decresc."]]), 2, 4, 7)).to eq([1.5, 1, 1])
        expect(at(loudness([0, "p"], words: [[0, "dolce"]]), 2)).to eq([2])
      end

      it "stays between ppp and fff" do
        hairpins = [[0, "crescendo"], [BAR, "stop"]]
        expect(at(loudness([0, "fff"], hairpins:), 1)).to eq([7])
      end

      it "ends a hairpin without a stop where the next one starts, or with the music" do
        pairs = described_class.paired([[0, "stop"], [48, "crescendo"], [96, "diminuendo"]], finish: BAR)
        expect(pairs.map { |swell| [swell.start, swell.stop, swell.way] }).to eq([[48, 96, 1], [96, BAR, -1]])
      end
    end
  end
end
