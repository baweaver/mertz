# typed: false
# frozen_string_literal: true

module Mertz
  module Theory
    RSpec.describe RuleOfTheOctave do
      it "puts a chord on each step, up and down" do
        up = RuleOfTheOctave.harmonize([0, 2, 4, 5, 7, 9, 11, 0], key: Key.parse("C")).join(" ")
        down = RuleOfTheOctave.harmonize([0, 11, 9, 7, 5, 4, 2, 0], key: Key.parse("C")).join(" ")
        expect(up).to eq("C G7/D C/E Dm7/F G F/A G7/B C")
        expect(down).to eq("C G/B D7/A G G7/F C/E G7/D C")
      end
    end
  end
end
