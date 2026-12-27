# typed: false
# frozen_string_literal: true

module Mertz
  module Voices
    RSpec.describe InnerLines do
      let(:measures) { Songs::Measure.count([[0, 4, 4]], finish: 768) }

      # A line of quarters around a pitch.
      def line(around, turns:, long: 48)
        turns.each_with_index.map { |by, at| [at * long, at * long + long, around + by] }
      end

      let(:bass) { line(40, turns: [0, 5, 7, 0], long: 192) }
      let(:second) { line(64, turns: [0, 2, 4, 5, 4, 2, 0, -1] * 2) }
      let(:viola) { line(55, turns: [0, -2, -3, -2, 0, 2, 3, 2] * 2) }

      def lines(*parts, count:) = described_class.new(parts.flatten(1).sort, count:, measures:).call

      it "finds the voices over the bass, one after another" do
        found = lines(bass, second, viola, count: 2)
        expect(found).to(contain_exactly(second, viola))
      end

      it "finds only as many as it is asked for" do
        expect(lines(bass, second, viola, count: 1).size).to(eq(1))
        expect(lines(bass, second, viola, count: 0)).to(be_empty)
      end

      it "has none where there is only a bass" do
        expect(lines(bass, count: 2)).to(be_empty)
      end

      it "gives the names of their notes by when they start" do
        names = described_class.new([*bass, *second].sort, count: 1, measures:).names
        expect(names.fetch(0)).to(eq([4]))
        expect(names.keys).to(eq(second.map(&:first)))
      end
    end
  end
end
