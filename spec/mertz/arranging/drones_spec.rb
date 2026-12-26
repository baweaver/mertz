# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    RSpec.describe Drones do
      def strikes(pitch, *beats) = beats.map { |beat| [beat * BEAT, (beat + 1) * BEAT, pitch] }

      it "finds a note that is struck over and over, but for the first time" do
        expect(described_class.in(strikes(55, 0, 1, 2, 3))).to(eq(Set[[48, 55], [96, 55], [144, 55]]))
      end

      it "leaves notes alone that come twice, or only now and then" do
        expect(described_class.in([*strikes(55, 0, 1), *strikes(57, 0, 4, 8, 12)])).to(be_empty)
      end
    end
  end
end
