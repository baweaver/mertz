# typed: false
# frozen_string_literal: true

module Mertz
  module Theory
    RSpec.describe VoiceLeading do
      it "moves each voice as little as possible" do
        moves = VoiceLeading.moves(from: midis("C3 E3 G3 C4"), to: midis("B2 D3 G3 B3"))
        expect(moves.map(&:semitones)).to eq([-1, -2, 0, -1])
      end

      it "hears parallel fifths" do
        expect(VoiceLeading.parallel?(from: midis("C3 G3"), to: midis("D3 A3"))).to be(true)
        expect(VoiceLeading.parallel?(from: midis("C3 G3"), to: midis("D3 F3"))).to be(false)
      end
    end
  end
end
