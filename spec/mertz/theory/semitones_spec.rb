# typed: false
# frozen_string_literal: true

module Mertz
  module Theory
    RSpec.describe Semitones do
      it "names a pitch with its octave" do
        expect([40, 61, 64].map { |pitch| described_class.note_name(pitch) }).to(eq(%w[E2 C#4 E4]))
      end

      it "moves a key signature along, with at most five flats" do
        expect([0, 1, 2, 5].map { |by| described_class.transposed_key(0, by:) }).to(eq([0, -5, 2, -1]))
      end

      it "knows what grinds" do
        expect([61, 73, 72, 85].map { |pitch| described_class.grinds?(60, pitch) }).to(eq([true, true, false, false]))
      end
    end
  end
end
