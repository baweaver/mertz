# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Simplifying
      RSpec.describe Allowance do
        let(:tab) {
          tab_of((0...4).flat_map { |bar| [[bar * BAR, bar * BAR + BAR, 45], [bar * BAR, bar * BAR + BAR, 64]] })
        }
        let(:allowance) { described_class.new(tab, ceiling: 2, highlights: [2..2]) }

        it "lets a highlight be harder than the rest" do
          expect(tab.measures.first(2).map { |measure| allowance.up_to(described_class::LANDING, measure:) }).to(
            eq([1, 3])
          )
          expect(tab.measures.first(2).map { |measure| allowance.highest_fret([measure]) }.uniq.size).to(eq(2))
        end

        it "finds nothing too hard in a few long notes" do
          expect([allowance.under?(tab), allowance.too_hard(tab), allowance.landings(tab)]).to(eq([true, [], []]))
        end
      end
    end
  end
end
