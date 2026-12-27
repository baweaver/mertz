# typed: false
# frozen_string_literal: true

module Mertz
  module Listening
    module Timing
      RSpec.describe Grid do
        # 4/4 in eighths. sizes are how many steps of each measure were played, and times are when.
        def grid(*sizes, times:)
          froms = sizes.each_index.map { |index| sizes.first(index).sum }
          bars = froms.zip(sizes).map { |from, size|
            Barlines::Bar.new(from:, places: [*0...size].map { |at| at % 8 })
          }
          part = Part.new(
            section: Pulse::Section.new(from: 0, to: sizes.sum, length: 0.25),
            meter: Meter.new(steps: 8, ticks: 24, beats: 4, unit: 4),
            bars:
          )
          described_class.new(times, parts: [part])
        end

        def steady(count) = Array.new(count) { |step| step * 0.25 }

        it "keeps its tempo to the end, though the last measure isn't full" do
          expect(grid(8, 8, 8, 5, times: steady(29)).tempos).to(eq([[0.0, 120.0]]))
          expect(grid(8, 8, 8, 7, times: steady(31)).tempos).to(eq([[0.0, 120.0]]))
        end

        it "starts at that tempo too, though the first measure isn't full" do
          expect(grid(3, 8, 8, 8, times: steady(27)).tempos).to(eq([[0.0, 120.0]]))
        end

        it "takes a measure with a step too many for a whole one" do
          times = [*steady(40), 2.125].sort
          expect(grid(8, 9, 8, 8, 8, times:).tempos).to(eq([[0.0, 120.0]]))
        end

        it "has no tempo for a few steps that are left over" do
          late = steady(32) + [8.0, 8.4, 8.8]
          expect(grid(8, 8, 8, 8, 3, times: late).tempos.size).to(eq(1))
        end

        it "writes another tempo where the music has one" do
          slower = steady(32) + Array.new(32) { |step| 8.0 + step * 0.5 }
          expect(grid(*[8] * 8, times: slower).tempos).to(eq([[0.0, 120.0], [768.0, 60.0]]))
        end
      end
    end
  end
end
