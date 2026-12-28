# typed: false
# frozen_string_literal: true

module Mertz
  module Listening
    module Sections
      RSpec.describe Ornaments do
        # Five steps a second.
        let(:grid) do
          part = Timing::Part.new(
            section: Timing::Pulse::Section.new(from: 0, to: 16, length: 0.2),
            meter: Timing::Meter.new(steps: 8, ticks: 24, beats: 4, unit: 4),
            bars: [0, 8].map { |from| Timing::Barlines::Bar.new(from:, places: (0...8).to_a) }
          )
          Timing::Grid.new(Array.new(17) { |step| step * 0.2 }, parts: [part])
        end

        def places(*starts) = described_class.new(starts, grid:).places

        it "puts a rolled chord on the step of its last note" do
          roll = [[0.84, 45], [0.92, 52], [1.0, 57]]
          expect(places([0.4, 76], *roll, [1.4, 77])).to(eq(roll.to_h { |start| [start, 5.0] }))
        end

        it "leaves a figure alone that goes on as quickly" do
          expect(places(*[45, 52, 57, 45, 52, 57].each_with_index.map { |pitch, at| [at * 0.1, pitch] })).to(be_empty)
        end

        it "leaves a high scale alone" do
          expect(places([0.8, 76], [0.9, 77], [1.0, 79])).to(be_empty)
        end

        it "writes a turn as even thirds up to the note after it" do
          turn = [[1.0, 73], [1.16, 75], [1.24, 73]]
          found = places([0.6, 71], *turn, [1.39, 71])
          expect(found.values_at(*turn)).to(match([5.0, be_within(0.01).of(5.67), be_within(0.01).of(6.33)]))
        end
      end
    end
  end
end
