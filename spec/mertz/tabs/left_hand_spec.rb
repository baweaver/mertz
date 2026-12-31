# typed: false
# frozen_string_literal: true

module Mertz
  module Tabs
    RSpec.describe LeftHand do
      # Each chord a beat after the one before, with a finger for each fret such as {4 => 2}, or as the solver has it.
      def steps(*chords)
        chords.each_with_index.map do |(tab, fingers), index|
          held = places(tab)
          shape = Guitar::Hand.fitted.finger(held)
          if fingers
            barre = fingers.values.count(1) > 1 ? Guitar::STRINGS - fingers.key(1) : 0
            shape = Guitar::Hand::Shape.new(places: held, cost: 0.0, fingers:, barre:)
          end

          tick = index * BEAT
          Guitar::Step.new(tick:, ends: held.to_h { |pitch, _, _| [pitch, tick + BEAT] }, shape:, cost: 0.0)
        end
      end

      def labels(...) = LeftHand.marks(steps(...)).transform_values(&:label)

      it "says nothing while the hand is in first position" do
        expect(labels(["x 3 2 0 1 0"], ["3 2 0 0 0 3"], ["0 0 0 0 0 0"])).to be_empty
      end

      it "marks a move, and the way back" do
        found = labels(["x x x x 1 x"], ["x x x x x 0"], ["x x 7 x x 9"], ["x x x x 8 x"], ["x x x x 1 x"])
        expect(found.keys).to eq([2 * BEAT, 4 * BEAT])
        expect(found.values.last).to eq("I")
      end

      it "gives the fingers of the first grip after a move only" do
        marks = LeftHand.marks(steps(["x x 7 x 5 x", {2 => 3, 4 => 1}], ["x x x x 8 x", {4 => 4}]))
        expect(marks.transform_values { |mark| [mark.label, mark.fingers] }).to eq(0 => ["V", {2 => 3, 4 => 1}])
      end

      it "goes by the fingers where the tab has them" do
        expect(labels(["x x x x x 7", {5 => 4}], ["x x x x x 4", {5 => 1}])).to eq(0 => "IV")
      end

      # Some tabs for other guitars go there, though Mertz stops at fret 19.
      it "names the highest frets too" do
        expect(labels(["x x x x x 24", {5 => 1}])).to eq(0 => "XXI")
      end

      it "marks a barre, and leaves its first finger to that" do
        marks = LeftHand.marks(steps(["5 7 7 6 5 5", {0 => 1, 1 => 3, 2 => 4, 3 => 2, 4 => 1, 5 => 1}]))
        expect(marks[0].label).to eq("C V")
        expect(marks[0].fingers).to eq(1 => 3, 2 => 4, 3 => 2)
      end

      it "marks a barre over a few strings as half of one" do
        expect(labels(["x x x 5 6 5", {3 => 1, 4 => 2, 5 => 1}])).to eq(0 => "½C V")
      end

      it "doesn't move the hand for one fret that a finger reaches" do
        reach = [["x x x x x 5", {5 => 1}], ["x x x x x 9", {5 => 4}], ["x x x x x 8", {5 => 4}]]
        expect(labels(*reach)).to eq(0 => "V")
      end
    end
  end
end
