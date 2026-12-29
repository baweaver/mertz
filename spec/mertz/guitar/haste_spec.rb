# typed: false
# frozen_string_literal: true

module Mertz
  module Guitar
    RSpec.describe Haste do
      # Moments as [tick, [[string, fret], ...]], at a quarter of a second for every quarter note.
      def rushed(*moments)
        tuning = [LOW_E, OPEN_A, OPEN_D, OPEN_G, OPEN_B, HIGH_E]
        steps = moments.map { |tick, places|
          places = places.map { |string, fret| [tuning[string] + fret, string, fret] }.sort
          shape = Hand.yardstick.finger(places)
          Step.new(tick:, ends: places.to_h { |pitch, _, _| [pitch, tick + EIGHTH] }, shape:, cost: 0.0)
        }
        described_class.in(steps, clock: Songs::Clock.new([[0, 240.0]]))
      end

      it "finds a shift for which there is no time" do
        far = [[4, 5]], [[4, 1]]
        expect(rushed([0, far[0]], [12, far[1]])).to(eq([12]))
        expect(rushed([0, far[0]], [96, far[1]])).to(be_empty)
      end

      it "takes just enough time for enough, however late in the piece it comes" do
        # A quarter of a beat at 100 is 0.15 seconds, and some of these come out a trillionth less.
        chords = [[[1, 2], [4, 3]], [[2, 2], [5, 3]]].cycle
        steps = Array.new(400) { |index|
          shape = Hand.yardstick.finger(chords.next.map { |string, fret| [0, string, fret] })
          Step.new(tick: index * BEAT / 4, ends: {}, shape:, cost: 0.0)
        }
        expect(described_class.in(steps, clock: Songs::Clock.new([[0, 100.0]]))).to(be_empty)
      end

      it "doesn't mind a finger that waits where it is needed" do
        expect(rushed([0, [[5, 3]]], [12, [[4, 1]]], [24, [[3, 2]]])).to(be_empty)
      end

      it "gives more time to more fingers" do
        chords = [[1, 3], [2, 2], [4, 1]], [[1, 7], [2, 9], [3, 9]]
        expect(rushed([0, chords[0]], [192, chords[1]])).to(be_empty)
        expect(rushed([0, chords[0]], [72, chords[1]])).to(eq([72]))
        expect(rushed([0, [[4, 1]]], [72, [[4, 7]]])).to(be_empty)
      end

      it "says which jumps no hand makes in the time" do
        expect(described_class.gap(from: [2, 4], to: [9])).to(eq(5))
        far = [[4, 12, 0.2], [4, EIGHTH, 0.4], [5, EIGHTH, 0.4], [5, EIGHTH, 0.6], [5, BEAT, 0.4]].map { |
            frets,
            ticks,
            seconds
          |
          described_class.too_far?(frets, ticks:, seconds:)
        }
        expect(far).to(eq([true, false, true, false, false]))
      end

      it "finds a chord right after another, though the left hand could hold both" do
        expect(rushed([0, [[1, 2], [4, 3]]], [12, [[2, 2], [5, 3]]])).to(eq([12]))
      end
    end
  end
end
