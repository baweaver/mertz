# typed: false
# frozen_string_literal: true

module Mertz
  module Voices
    RSpec.describe TuneBelow do
      let(:figure) { (0...48).map { |at| [at * 16, at * 16 + 16, [76, 83, 80, 88][at % 4]] } }
      let(:tune) { [59, 61, 59, 57, 61, 62, 61, 57] }

      def slow(pitches) = pitches.each_with_index.map { |pitch, at| [at * 96, at * 96 + 96, pitch] }

      # How many notes run on over a tune, with these in each hand.
      def found(right, left) = described_class.figures(blank_song.with(tracks: [right, left]), lead: [0]).size

      it "finds what the right hand runs on with while the left one sings" do
        expect(found(figure, slow(tune))).to eq(figure.size)
      end

      it "takes no bass for a tune, since that leaps" do
        expect(found(figure, slow([45, 57, 50, 57, 45, 52, 57, 45]))).to eq(0)
      end

      it "takes a line that leaps for the tune where the right hand rocks between chords" do
        chords = (0...32).flat_map { |at|
          [[64, 68], [66, 70]][at % 2].map { |pitch| [at * 24, at * 24 + 24, pitch] }
        }
        expect(found(chords, slow([42, 49, 58, 56, 51, 54, 53, 42]))).to eq(chords.size)
      end

      it "asks for more than a few notes" do
        expect(found(figure.first(24), slow(tune.first(4)))).to eq(0)
      end

      it "leaves a figure alone that both hands share" do
        right, left = figure.partition.with_index { |_, at| at.even? }
        expect(found(right, [*left, *slow(tune)].sort)).to eq(0)
      end
    end
  end
end
