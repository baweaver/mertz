# typed: false
# frozen_string_literal: true

module Mertz
  module Voices
    RSpec.describe Breaths do
      # Eight quarters to a phrase, with the last one held.
      def phrases(rest: 0)
        Array
          .new(4) { |phrase|
            Array.new(7) { |place|
              start = phrase * 384 + place * 48
              [start, start + (place == 6 ? 96 - rest : 48), 60 + place]
            }
          }
          .flatten(1)
      end

      let(:measures) { Songs::Measure.count([[0, 4, 4]], finish: 4 * 384) }

      it "starts a phrase after a long note, in the same place each time" do
        expect(described_class.new(phrases, measures:).starts).to(eq([0, 384, 768, 1152]))
      end

      it "starts a phrase after a rest" do
        expect(described_class.new(phrases(rest: 24), measures:).starts).to(eq([0, 384, 768, 1152]))
      end

      it "has nothing to find without a tune" do
        expect(described_class.new([], measures:).starts).to(be_empty)
      end
    end
  end
end
