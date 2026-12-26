# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    RSpec.describe Statistics do
      it "measures from the average, in usual distances" do
        expect(described_class.standard([1.0, 3.0])).to(eq([-1.0, 1.0]))
      end

      it "finds nothing unusual where all are the same" do
        expect(described_class.standard([2.0, 2.0])).to(eq([0.0, 0.0]))
        expect(described_class.standard([])).to(be_empty)
      end
    end
  end
end
