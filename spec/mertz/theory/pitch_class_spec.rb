# typed: false
# frozen_string_literal: true

module Mertz
  module Theory
    RSpec.describe PitchClass do
      it "spells what an interval says" do
        expect((PitchClass["C"] + :minor_third).to_s).to eq("Eb")
        expect((PitchClass["C"] + :augmented_fourth).to_s).to eq("F#")
        expect((PitchClass["C"] + :diminished_fifth).to_s).to eq("Gb")
        expect((PitchClass["Eb"] - :minor_third).to_s).to eq("C")
        expect((PitchClass["B"] + 1).to_s).to eq("C")
        expect { PitchClass["C"] + :wrong }.to raise_error(Error, /interval/)
      end

      it "tells one sound from one spelling" do
        expect(PitchClass["F#"]).to be_enharmonic("Gb")
        expect(PitchClass["F#"]).not_to eq(PitchClass["Gb"])
        expect(%w[F# Gb C].map { |name| PitchClass[name].enharmonic.to_s }).to eq(%w[Gb F# C])
      end
    end
  end
end
