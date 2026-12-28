# typed: false
# frozen_string_literal: true

module Mertz
  module Voices
    RSpec.describe Gait do
      # Four measures of sixteenths, with a tune on every beat.
      let(:measures) { Songs::Measure.count([[0, 4, 4]], finish: 4 * BAR) }
      let(:moments) { (0...4 * BAR).step(12).to_a }
      let(:beats) { (0...4 * BAR).step(BEAT).to_set }

      def gait(tune: beats) = described_class.new(moments, tune:, measures:)

      it "gives up a place in the beat that is mostly empty, and leaves the others" do
        second = moments.select { |tick| tick % BEAT == 12 }
        left = moments.to_set - second.drop(6)
        expect(gait.stray(left)).to(eq(second.first(6).to_set))
      end

      it "leaves a figure alone that is whole, or nearly" do
        expect(gait.stray(moments.to_set)).to(be_empty)
        expect(gait.stray(moments.to_set - [12, 60])).to(be_empty)
      end

      it "knows where the tune only holds a note" do
        waiting = gait(tune: Set[0, BEAT, 3 * BEAT])
        expect([12, BEAT, 60, 3 * BEAT, 156].map { |tick| waiting.held?(tick) }).to(
          eq([false, false, true, false, false])
        )
      end
    end
  end
end
