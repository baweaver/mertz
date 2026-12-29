# typed: false
# frozen_string_literal: true

module Mertz
  module Songs
    RSpec.describe Measure do
      def beats_of(*meter) = described_class.count([[0, *meter]], finish: 1).first.beat_places

      it "has a beat for each quarter, and for three eighths in 6/8" do
        expect(beats_of(3, 4)).to(eq([0, 48, 96]))
        expect(beats_of(6, 8)).to(eq([0, 72]))
        expect(beats_of(12, 8)).to(eq([0, 72, 144, 216]))
        expect(beats_of(2, 8)).to(eq([0]))
      end

      it "counts beats from its own start" do
        second = described_class.count([[0, 3, 8], [72, 4, 4]], finish: 200).last
        expect(second.on_beat?(120)).to(be(true))
        expect(second.on_beat?(96)).to(be(false))
      end

      it "has a strong beat in the middle if there is a beat" do
        four, three = [4, 3].map { |beats| described_class.count([[0, beats, 4]], finish: BEAT).first }
        strong = [four, three].map { |measure|
          (0...measure.stop).step(24).select { |tick| measure.on_strong_beat?(tick) }
        }
        expect(strong).to(eq([[0, 2 * BEAT], [0]]))
      end

      it "finds the measure of a tick, or the last one" do
        measures = described_class.count([[0, 4, 4]], finish: 400)
        expect([0, 191, 192, 5000].map { |tick| described_class.at(measures, tick:).number }).to(eq([1, 1, 2, 3]))
      end
    end
  end
end
