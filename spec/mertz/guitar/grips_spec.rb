# typed: false
# frozen_string_literal: true

module Mertz
  module Guitar
    RSpec.describe Grips do
      # Chords as rows of frets, such as "x 3 2 0 1 0", one every so many seconds.
      def grips(*chords, seconds: 0.25)
        steps = chords.each_with_index.map { |chord, index|
          held = places(chord)
          shape = Hand.yardstick.finger(held)
          Step.new(
            tick: index * BEAT,
            ends: held.to_h { |pitch, _, _| [pitch, (index + 1) * BEAT] },
            shape:,
            cost: 0.0
          )
        }
        described_class.new(steps, clock: Songs::Clock.new([[0, 60 / seconds]]))
      end

      let(:low) { "x 3 2 x 1 x" }
      let(:high) { "x x 9 9 x 8" }

      it "counts the chords that the hand has to go to" do
        found = grips(low, high, low, high)
        expect(found.grips).to(eq([1, 2, 3].map { |beat| beat * BEAT }))
        expect(found.moves).to(eq(found.grips))
      end

      it "doesn't count a chord that is held, nor what the same grip has room for" do
        expect(grips(low, low, "x 3 x x x x", low).grips).to(be_empty)
        expect(grips("x 3 x x x x", "x x 2 x 1 x").grips).to(be_empty)
      end

      it "counts a chord in the same position that the hand has to let go for" do
        expect(grips("1 3 3 x x x", "x x x 2 3 4").grips).to(eq([BEAT]))
      end

      it "doesn't count single notes, or chords that can be prepared" do
        expect(grips(low, "x x x x x 9", low, "x x x x x 9").grips).to(eq([2 * BEAT]))
        expect(grips(low, high, low, seconds: described_class::QUICK).grips).to(be_empty)
      end

      it "says where there are too many in a row" do
        calm = grips(low, high, low, high, low)
        expect([calm.over, calm.busiest.grips, calm.busiest.over?]).to(eq([[], 4, false]))
        busy = grips(low, high, low, high, low, high)
        expect(busy.busiest).to(
          have_attributes(start: BEAT, stop: 5 * BEAT, seconds: 4.0, grips: 5, moves: 5, over?: true)
        )
      end

      it "allows fewer a second for longer" do
        # Seven strokes of each chord make a new grip every 1.75 seconds.
        slow = -> (changes) { grips(*(0..changes).flat_map { |index| [index.even? ? low : high] * 7 }) }
        expect(slow[8].over).to(be_empty)
        expect(slow[10].over.map(&:seconds).uniq).to(eq([16.0]))
      end

      it "has no busiest passage in a piece without any" do
        expect(grips(low).busiest).to(be_nil)
      end
    end
  end
end
