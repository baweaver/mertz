# typed: false
# frozen_string_literal: true

module Mertz
  module Judging
    RSpec.describe Differences do
      def between(ours, theirs)
        Differences.between(ours, theirs).map { |mine, other| [mine.to_a, other.to_a] }
      end

      it "finds a note that was swapped for another" do
        expect(between([1, 2, 3, 4], [1, 2, 9, 4])).to eq([[[2], [2]]])
      end

      it "ignores notes that only one side has" do
        expect(between([1, 2, 3], [1, 2, 7, 8, 3])).to be_empty
      end

      it "takes two lines with nothing in common as one difference" do
        expect(between([1, 2], [3])).to eq([[[0, 1], [0]]])
      end
    end
  end
end
