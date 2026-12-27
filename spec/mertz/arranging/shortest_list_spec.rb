# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    RSpec.describe ShortestList do
      let(:prices) { {tea: [0.0, 0.0, 0.0, 4.0], coffee: [4.0, 4.0, 4.0, 0.0], water: [0.9, 0.9, 0.9, 0.9]} }

      def chosen(cost) = described_class.of(prices, without: [6.0] * 4, cost:)

      it "takes what saves the most, and more as long as it is worth it" do
        expect(chosen(0.5)).to(eq(%i[water tea coffee]))
        expect(chosen(2.0)).to(eq(%i[water tea]))
        expect(chosen(50.0)).to(eq(%i[water]))
      end

      it "takes the first of two that save as much" do
        expect(described_class.of({a: [1.0], b: [1.0]}, without: [2.0], cost: 1.0)).to(eq(%i[a]))
      end

      it "has nothing to choose from nothing" do
        expect(described_class.of({}, without: [], cost: 1.0)).to(eq([]))
      end
    end
  end
end
