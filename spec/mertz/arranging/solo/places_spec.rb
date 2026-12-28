# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Solo
      RSpec.describe Places do
        # The same figure in every beat.
        let(:notes) {
          (0...16).map { |at| Sounding.new(start: at * 24, stop: at * 24 + 24, pitch: [45, 52, 57, 52][at % 4]) }
        }

        def places(**options, &choices)
          described_class.new(notes, choices: notes.each_with_index.map(&choices), **options).call
        end

        it "moves a note with those around it, though it could stay" do
          found = places { |_, index| index == 6 ? {0 => 0.0, 1 => 2.0} : {1 => 2.0} }
          expect(found).to(eq([1] * 16))
        end

        it "leaves out a note that has no room where the others are" do
          found = places { |_, index| index == 6 ? {-1 => 2.0} : {0 => 0.0} }
          expect(found[6]).to(be_nil)
          expect(found.compact).to(eq([0] * 15))
        end

        it "keeps the next note of a figure with it, though it leaps" do
          # C, G and E an octave higher, over and over. The highest could stay, and the others have to go up.
          leaping = (0...12).map { |at| Sounding.new(start: at * 24, stop: at * 24 + 24, pitch: [36, 43, 52][at % 3]) }
          choices = leaping.map { |note| note.pitch == 52 ? {0 => 0.0, 1 => 2.0} : {1 => 2.0} }
          expect(described_class.new(leaping, choices:).call).to(eq([1] * 12))
        end

        it "keeps such a note if it is told to" do
          found = places(keep: Set[6]) { |_, index| index == 6 ? {-1 => 2.0} : {0 => 0.0} }
          expect(found[6]).to(eq(-1))
        end
      end
    end
  end
end
