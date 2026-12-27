# typed: false
# frozen_string_literal: true

module Mertz
  module Common
    RSpec.describe Surroundings do
      let(:around) { described_class.along([1, 2, 9, 3], at: [0, 10, 20, 60], within: 25) { true } }

      it "lets every place see what is around it, and not itself" do
        expect((0..3).map { |index| around.around(index) }).to(eq([[1, 2], [0, 2], [0, 1], []]))
      end

      it "asks every place the same question, and gets a list of the same shape" do
        lonely = around.ask { |item, near, _|
          near.any? && near.all? { |other| (around.items[other] - item).abs > 5 }
        }
        expect(lonely).to(eq([false, false, true, false]))
      end

      it "only sees what is near in the way that was asked for" do
        small = described_class.along([1, 2, 9], at: [0, 0, 0], within: 5) { |one, other| (one - other).abs < 5 }
        expect((0..2).map { |index| small.around(index) }).to(eq([[1], [0], []]))
      end
    end
  end
end
