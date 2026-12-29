# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    RSpec.describe Height do
      # Quarter notes, one after another, in C major.
      def song(*pitches)
        notes = pitches.each_with_index.map { |pitch, index| [index * 48, index * 48 + 48, pitch] }
        Songs::Midi::Song.new(tracks: [notes], tempos: [[0.0, 90.0]], meters: [[0, 4, 4]], keys: [[0.0, 0]])
      end

      let(:cello) { song(36, 43, 48, 50, 38, 43, 47, 48, 36, 41, 45, 48, 36, 43, 40, 36) }

      it "prefers another octave to another key" do
        expect(described_class.new(cello).best(tuning: "standard", now: 0)).to eq(12)
      end

      # Two octaves and a fifth fit in no octave of their own.
      it "takes another key if no octave has room" do
        wide = song(36, 43, 48, 55, 60, 64, 67, 72, 36)
        expect(described_class.new(wide).best(tuning: "standard", now: 0)).to eq(4)
      end

      it "leaves alone what fits, and moves the rest only if that is much better" do
        low, high = [0, 12].map { |transpose| Converter.call(cello, title: "x", transpose:) }
        expect([low, high].map { |tab| described_class.fits?(tab) }).to eq([false, true])
        expect(described_class.better?(high, low)).to be(true)
        expect(described_class.better?(low, low)).to be(false)
      end
    end
  end
end
