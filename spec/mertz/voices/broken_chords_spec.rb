# typed: false
# frozen_string_literal: true

module Mertz
  module Voices
    RSpec.describe BrokenChords do
      let(:figure) { (0...24).map { |at| [at * 16, at * 16 + 16, [76, 83, 80, 88][at % 4]] } }
      let(:tune) { [59, 61, 59, 57].each_with_index.map { |pitch, at| [at * 96, at * 96 + 96, pitch] } }

      it "finds a figure over a tune that sings" do
        expect(described_class.in([*figure, *tune].sort)).to(eq(figure.to_set { |start, _, pitch| [start, pitch] }))
      end

      it "finds none where nothing else is there, or where it is a scale" do
        scale = (0...24).map { |at| [at * 16, at * 16 + 16, 60 + at] }
        expect(described_class.in(figure)).to(be_empty)
        expect(described_class.in([*scale, *tune].sort)).to(be_empty)
      end
    end
  end
end
