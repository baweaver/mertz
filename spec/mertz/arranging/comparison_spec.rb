# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    RSpec.describe Comparison do
      let(:pitches) { [64, 65, 67, 69, 67, 65, 64, 62] }
      let(:comparison) { described_class.new(blank_song.with(tracks: [line(pitches), line([40] * 8)])) }
      let(:torn) { tab(64, 53, 67, 57, 67, 65, 64, 62) }

      def line(pitches, length: BEAT) = pitches.each_with_index.map { |pitch, at|
        [at * length, (at + 1) * length, pitch]
      }

      def tab(*pitches) = tab_of(line(pitches), octaves: false)

      it "wants most of the tune in its octave" do
        expect([tab(*pitches), torn, tab(*pitches.first(6))].map { |one| comparison.carried?(one) }).to(
          eq([true, false, false])
        )
      end

      it "has enough where most of the tune is there, and low enough on the neck" do
        high = tab(*pitches.map { |pitch| pitch + 12 })
        expect([tab(*pitches), torn, high].map { |one| comparison.enough?(one) }).to eq([true, false, false])
        expect(comparison.carried?(high)).to be(true)
      end

      it "takes a found tune if it has more of it" do
        expect(comparison.better?(tab(*pitches), planned: torn)).to be(true)
        expect(comparison.better?(torn, planned: tab(*pitches))).to be(false)
      end

      it "takes a found tune if the plan sank two octaves, though it carries no more" do
        written = pitches.map { |pitch| pitch + 12 }
        high = described_class.new(blank_song.with(tracks: [line(written), line([40] * 8)]))
        sunk = tab(*written.map { |pitch| pitch - 24 })
        expect([high.enough?(sunk), high.better?(tab(*pitches), planned: sunk)]).to eq([false, true])
        expect(high.better?(tab(*pitches.first(6)), planned: sunk)).to be(false)
      end

      it "keeps what the plan made if the other is too high" do
        high = tab(*pitches.map { |pitch| pitch + 12 })
        expect([described_class.reachable?(high), comparison.better?(high, planned: torn)]).to eq([false, false])
      end

      it "takes a found tune with a few high notes if the plan tore more than that" do
        few = tab(*pitches.first(7), 77)
        comparison = described_class.new(blank_song.with(tracks: [line([*pitches.first(7), 77]), line([40] * 8)]))
        expect(described_class.reachable?(few)).to be(false)
        expect(comparison.better?(few, planned: tab(64, 53, 67, 57, 67, 65, 64, 65))).to be(true)
        expect(comparison.better?(few, planned: tab(*pitches.first(7)))).to be(true)
      end

      it "takes the tab with a tune in the left hand over one with what runs on above it" do
        figure = (0...48).map { |at| [at * 16, at * 16 + 16, [64, 71, 68, 76][at % 4]] }
        low = line([59, 61, 59, 57, 61, 62, 61, 57], length: 96)
        comparison = described_class.new(blank_song.with(tracks: [figure, low]))
        sung, running = [low, figure].map { |notes| tab_of(notes, octaves: false) }
        expect(comparison.better?(sung, planned: running)).to be(true)
      end

      it "counts the moments that the hand is late for" do
        allow(Guitar::Haste).to receive(:in) { |steps, **| steps.size == 8 ? [1, 2, 3, 4, 5] : [] }
        expect(comparison.better?(tab(*pitches), planned: tab(*pitches.first(4)))).to be(false)
      end

      it "looks no further than a plan that is whole" do
        whole, short = tab(*pitches), tab(*pitches.first(7))
        expect([whole, short].map { |one| comparison.enough?(one) }).to eq([true, false])
      end

      it "takes a lower tune only for one that is torn a good deal more" do
        low = tab(*pitches.map { |pitch| pitch - 12 })
        little = tab(*pitches.first(6), 52, 50)
        expect([little, torn].map { |planned| comparison.better?(low, planned:) }).to eq([false, true])
      end
    end
  end
end
