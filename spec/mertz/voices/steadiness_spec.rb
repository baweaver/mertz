# typed: false
# frozen_string_literal: true

module Mertz
  module Voices
    RSpec.describe Steadiness do
      let(:notes) { (0...16).map { |at| [at * BEAT, at * BEAT + BEAT, [57, 60, 64, 60][at % 4]] } }
      let(:song) { blank_song.with(tracks: [notes]) }

      # With some notes an octave down.
      def score(*low)
        moved = notes.each_with_index.map { |(start, stop, pitch), at|
          [start, stop, low.include?(at) ? pitch - 12 : pitch]
        }
        described_class.new(song, tab_of(moved, octaves: false)).score
      end

      it "is whole where everything stays or moves together" do
        expect([score, score(*0...16)]).to(eq([1.0, 1.0]))
      end

      it "drops with every note that goes its own way" do
        expect(score(5)).to(be_between(0.7, 0.95))
        expect(score(1, 5, 9, 13)).to(be < score(5))
      end
    end
  end
end
