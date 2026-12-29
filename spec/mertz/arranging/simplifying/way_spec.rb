# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Simplifying
      RSpec.describe Way do
        it "says where something may accompany the tune" do
          waltz = Songs::Measure.count([[0, 3, 4]], finish: 3 * BEAT).first
          sixteenths = Array.new(12) { |at| at * BEAT / 4 }
          played = described_class::PACES.map { |pace|
            sixteenths.count { |tick| described_class.new(pace:).plays?(tick, measure: waltz) }
          }
          expect(played).to(eq([12, 6, 3]))
        end

        it "keeps the rhythm unless it is told otherwise" do
          expect(described_class.new).to(be_running)
          expect(described_class.new(pace: :beats)).not_to(be_running)
        end
      end
    end
  end
end
