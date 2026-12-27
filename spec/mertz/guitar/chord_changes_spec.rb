# typed: false
# frozen_string_literal: true

module Mertz
  module Guitar
    RSpec.describe ChordChanges do
      def steps(*chords)
        notes = chords.each_with_index.flat_map { |chord, index|
          places(chord).map { |pitch, _, _| [index * BEAT, (index + 1) * BEAT, pitch] }
        }
        exact = chords.each_with_index.to_h { |chord, index|
          [index * BEAT, places(chord).map { |_, string, fret| [string, fret] }]
        }
        converter = Arranging::Converter.new(blank_song.with(tracks: [notes]), title: "x", octaves: false)
        converter.tab(tuning: "standard", constraints: Constraints.new(exact:))
      end

      def cost(*chords) = steps(*chords).then { |tab| ChordChanges.costs(tab.steps, clock: tab.clock).sum }

      it "costs nothing to hold a chord, or to keep fingers down" do
        expect(cost("x 3 2 0 1 0", "x 3 2 0 1 0")).to eq(0)
        expect(cost("x 3 2 0 1 0", "x 0 2 2 1 0")).to be < cost("x 3 2 0 1 0", "x x 0 2 3 2")
      end

      it "costs less to slide a shape than to change it" do
        expect(cost("x x 2 2 2 x", "x x 7 7 7 x")).to be < cost("x x 2 2 2 x", "3 2 0 0 0 3")
      end
    end
  end
end
