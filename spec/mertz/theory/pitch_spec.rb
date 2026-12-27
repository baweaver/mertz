# typed: false
# frozen_string_literal: true

module Mertz
  module Theory
    RSpec.describe Pitch do
      it "keeps its spelling across the octave line" do
        expect(%w[Cb4 B#3 D2].map { |name| Pitch.parse(name).midi }).to eq([59, 60, 38])
        expect(%w[Cb4 B#3 F#3].map { |name| Pitch.parse(name).to_s }).to eq(%w[Cb4 B#3 F#3])
      end

      it "moves by named intervals and by semitones" do
        expect((Pitch.parse("C4") + :octave).to_s).to eq("C5")
        expect((Pitch.parse("C5") + :major_third).to_s).to eq("E5")
        expect((Pitch.parse("C4") - :minor_third).to_s).to eq("A3")
        expect((Pitch.parse("C4") - 1).to_s).to eq("B3")
      end
    end
  end
end
