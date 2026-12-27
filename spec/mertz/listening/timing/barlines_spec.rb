# typed: false
# frozen_string_literal: true

module Mertz
  module Listening
    module Timing
      RSpec.describe Barlines do
        let(:meter) { Meter.new(steps: 12, ticks: 12, beats: 3, unit: 4) }
        let(:measure) { [6.0, -1.0, 0.0, -1.0, 2.0, -1.0, 0.0, -1.0, 2.0, -1.0, 0.0, -1.0] }

        def starts(accents) = described_class.new(accents, meter:).starts

        it "finds where whole measures start" do
          expect(starts([0.0, -1.0, 2.0, *measure * 4])).to(eq([3, 15, 27, 39]))
        end

        it "goes on from a step too many, and from one too few" do
          longer = [*measure * 3, *measure.first(5), -1.0, *measure.drop(5), *measure * 3]
          expect(starts(longer)).to(eq([0, 12, 24, 36, 49, 61, 73]))
          shorter = [*measure * 3, *measure.first(5), *measure.drop(6), *measure * 3]
          expect(starts(shorter)).to(eq([0, 12, 24, 36, 47, 59, 71]))
        end

        it "keeps the beats of a measure that slipped in their places" do
          longer = [*measure * 3, *measure.first(5), -1.0, *measure.drop(5), *measure * 3]
          bar = described_class.new(longer, meter:).call.fetch(3)
          expect(bar.size).to(eq(13))
          expect([bar.places.first, bar.places.last]).to(eq([0, 11]))
          expect(bar.places[9]).to(eq(8))
        end

        it "isn't led astray by one loud note" do
          accents = measure * 6
          accents[25] = 7.0
          expect(starts(accents)).to(eq([0, 12, 24, 36, 48, 60]))
        end
      end
    end
  end
end
