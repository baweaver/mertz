# typed: false
# frozen_string_literal: true

module Mertz
  module Harmonizing
    RSpec.describe ChordFinder do
      def names(score) = ChordFinder.new(score).measures.map { |harmony| harmony.chord.to_s }

      it "names block chords and broken ones" do
        expect(
          names(score(["C3+E3+G3+C4:4"], ["B2+D3+F3+G3:4"], ["A2:1 C3:1 E3:1 A3:1"]))
        )
          .to eq(%w[C G7/B Am])
      end

      it "follows the opening of the first cello suite" do
        bars = [
          "G2 D3 B3 A3 B3 D3 B3 D3",
          "G2 E3 C4 B3 C4 E3 C4 E3",
          "G2 F#3 C4 B3 C4 F#3 C4 F#3",
          "G2 G3 B3 A3 B3 G3 B3 G3"
        ]
        music = score(
          *bars.map { |bar|
            [(bar.split * 2).map { |name| "#{name}:1/4" }.join(" ")]
          },
          fifths: 1
        )
        expect(names(music)).to eq(%w[G C/G F#dim G])
      end

      it "hears a change inside a bar" do
        music = score(["C3+E3+G3:2 G2+B2+D3+F3:2"])
        expect(ChordFinder.new(music).changes.map { |harmony| harmony.chord.to_s }).to eq(%w[C G7])
      end

      it "names the notes a chord doesn't explain" do
        music = score(["C4:1 D4:1 E4:1 F4:1/2 E4:1/2", "C3+G3:4"])
        kinds = ChordFinder
          .new(music)
          .measures
          .first
          .embellishments
          .to_h { |extra| [extra.note.pitch.to_s, extra.kind] }
        expect(kinds).to eq("D4" => :passing, "F4" => :neighbor)
      end
    end
  end
end
