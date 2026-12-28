# typed: false
# frozen_string_literal: true

module Mertz
  module Songs
    RSpec.describe Grids do
      it "counts beats from where the first one starts" do
        grids = described_class.new(origin: 24, found: {0 => Midi::TRIPLET_GRID})
        expect([0, 24, 71, 72].map { |tick| grids.beat_at(tick) }).to(eq([-1, 0, 0, 1]))
        expect([0, 24, 48, 72].map { |tick| grids.on_beat?(tick) }).to(eq([false, true, false, true]))
        expect(grids.start_of(1)).to(eq(72))
        expect([-1, 0, 1].map { |beat| grids.triplets?(beat) }).to(eq([false, true, false]))
      end
    end
  end
end
