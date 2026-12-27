# typed: false
# frozen_string_literal: true

module Mertz
  module Common
    RSpec.describe CheapestPath do
      it "finds the way that costs least as a whole, though its first step costs more" do
        steps = [[1, 5], [6], [7]]
        total, path = described_class.find(steps) { |before, option|
          before.empty? ? option : (option - before.last) ** 2
        }
        expect([total, path]).to(eq([7.0, [5, 6, 7]]))
      end
    end
  end
end
