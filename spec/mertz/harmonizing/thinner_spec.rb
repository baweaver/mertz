# typed: false
# frozen_string_literal: true

module Mertz
  module Harmonizing
    RSpec.describe Thinner do
      it "keeps the outside and the tritone" do
        expect(Thinner.thin(midis("G2 D3 F3 G3 B3 D4 G4")).kept).to eq(midis("G2 F3 B3 G4"))
        expect { Thinner.thin(midis("C2 E3 C5")) }.to raise_error(Error, /outer notes/)
      end
    end
  end
end
