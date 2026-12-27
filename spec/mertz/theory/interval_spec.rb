# typed: false
# frozen_string_literal: true

module Mertz
  module Theory
    RSpec.describe Interval do
      it "tells an augmented fourth from a diminished fifth" do
        fourth, fifth = described_class[:augmented_fourth], described_class[:diminished_fifth]
        expect(fourth.semitones).to(eq(fifth.semitones))
        expect(fourth.fifths).not_to(eq(fifth.fifths))
        expect(described_class[:tritone].to_s).to(eq("augmented fourth"))
      end

      it "agrees with the line of fifths about every interval" do
        expect(described_class::ALL.map { |interval| (interval.fifths * 7 - interval.semitones) % OCTAVE }.uniq).to(
          eq([0])
        )
      end

      it "says so when it doesn't know one" do
        expect { described_class[:wolf] }.to(raise_error(Error, /wolf/))
      end
    end
  end
end
