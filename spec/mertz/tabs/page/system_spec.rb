# typed: false
# frozen_string_literal: true

module Mertz
  module Tabs
    RSpec.describe Page::System do
      def system(far: [], lift: 0.0)
        described_class.new(
          placed: [],
          near: [],
          far:,
          hairpins: [],
          arcs: [],
          lift:,
          scale: 1.0,
          right: 100.0,
          last: true
        )
      end

      let(:words) { [Page::Word.new(said: "dolce", x: 0.0, size: 9)] }

      it "takes more room for words, and for slurs under what stands over the strings" do
        plain, said, lifted, both = system, system(far: words), system(lift: 8.0), system(far: words, lift: 8.0)
        expect([plain, said, lifted, both].map(&:raised)).to(eq([0.0, 11.0, 8.0, 19.0]))
        expect(lifted.near_row - plain.near_row).to(eq(8.0))
        expect(lifted.far_row - plain.far_row).to(eq(8.0))
        expect(both.hairpin_row - said.hairpin_row).to(eq(8.0))
      end
    end
  end
end
