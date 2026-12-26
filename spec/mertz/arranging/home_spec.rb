# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    RSpec.describe Midi::Song do
      # B repeats over a bass that comes home to E, with one sharp.
      def song(*basses, sharps: 1)
        pedal = Array.new(basses.size * 8) { |at| [at * 24, at * 24 + 24, 71] }
        low = basses.each_with_index.map { |pitch, bar| [bar * 192, bar * 192 + 192, pitch] }
        described_class.new(tracks: [pedal, low], tempos: [[0.0, 90.0]], meters: [[0, 4, 4]], keys: [[0.0, sharps]])
      end

      it "is at home where the bass ends, if the key signature agrees" do
        expect(song(40, 45, 47, 40).home).to(eq(4))
        expect(song(43, 45, 38, 43).home).to(eq(7))
      end

      it "goes by the longest notes if it ends somewhere else" do
        expect(song(40, 40, 40, 47).home).to(eq(song(40, 40, 40, 45).home))
      end
    end
  end
end
