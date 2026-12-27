# typed: false
# frozen_string_literal: true

module Mertz
  module Common
    RSpec.describe Sorting do
      it "keeps ties in the order they came in" do
        words = (0...50).map { |index| [index % 2, index] }
        sorted = described_class.stable_sort_by(words, &:first)
        expect(sorted).to(eq(words.select { |half, _| half.zero? } + words.select { |half, _| half == 1 }))
      end
    end
  end
end
