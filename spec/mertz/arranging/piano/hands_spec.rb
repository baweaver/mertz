# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Piano
      RSpec.describe Hands do
        # Tracks of chords at these pitches, one after the other.
        def hands(*tracks)
          notes = tracks.map { |chord|
            Array.new(4) { |beat| chord.map { |one| [beat * BEAT, (beat + 1) * BEAT, one] } }.flatten(1)
          }
          described_class.new(blank_song.with(tracks: notes))
        end

        it "takes the higher half of the tracks for the right hand, and skips empty ones" do
          expect(hands([64], [], [40, 47]).then { |one| [one.right, one.left] }).to eq([[0], [2]])
          expect(hands([40, 47], [64]).then { |one| [one.right, one.left] }).to eq([[1], [0]])
        end

        it "looks for the tune with a singer, or else in the right hand" do
          expect(hands([72], [60, 64], [40, 47]).lead).to eq([0])
          expect(hands([72, 76], [60, 64], [40, 47]).lead).to eq([0, 1])
          expect(hands([72], [40, 47]).lead).to eq([0])
        end

        it "can't split music on one track" do
          expect { hands([64, 40]) }.to raise_error(Error, /each hand on its own track/)
        end
      end
    end
  end
end
