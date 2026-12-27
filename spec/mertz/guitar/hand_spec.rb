# typed: false
# frozen_string_literal: true

module Mertz
  module Guitar
    RSpec.describe Hand do
      it "holds an open C chord with three fingers" do
        shape = Hand.fitted.finger(places("x 3 2 0 1 0"))
        expect(shape.fingers.values.uniq.size).to eq(3)
        expect(Hand.fitted.grip(shape.places, fingers: shape.fingers, barre: shape.barre)).to eq(0)
      end

      it "can't stretch seven frets" do
        expect(Hand.fitted.finger(places("1 x x x x 8"))).to be_nil
      end
    end
  end
end
