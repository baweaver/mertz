# typed: false
# frozen_string_literal: true

module Mertz
  module Common
    RSpec.describe Neighbors do
      it "goes through a list two at a time" do
        expect(described_class.in([1, 2, 3])).to(eq([[1, 2], [2, 3]]))
        expect(described_class.in([1])).to(eq([]))
      end
    end
  end
end
