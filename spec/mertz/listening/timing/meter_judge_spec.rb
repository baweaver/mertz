# typed: false
# frozen_string_literal: true

module Mertz
  module Listening
    module Timing
      RSpec.describe MeterJudge do
        # Accents that stand out on the first step of a measure, and less on its beats.
        def meter(steps, beat:, length:)
          line = Array.new(steps * 12) { |at| (at % steps).zero? ? 2.0 : (at % beat).zero? ? 0.7 : -0.5 }
          described_class.new([line] * 4, length:, likeness: []).call.to_s
        end

        it "tells three from four, and what is written in sixteenths from what is in eighths" do
          expect(meter(16, beat: 4, length: 0.14)).to(eq("4/4"))
          expect(meter(8, beat: 2, length: 0.25)).to(eq("4/4"))
          expect(meter(12, beat: 4, length: 0.14)).to(eq("3/4"))
        end

        it "tells two groups of three from three groups of two" do
          expect(meter(12, beat: 6, length: 0.16)).to(eq("6/8"))
        end
      end
    end
  end
end
