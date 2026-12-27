# typed: false
# frozen_string_literal: true

module Mertz
  module Harmonizing
    RSpec.describe KeyAdvisor do
      it "ranks keys with open strings first" do
        advice = KeyAdvisor.new(Scores::Score.new(fixture("minuet.musicxml")))
        expect(advice.home.to_s).to eq("G major")
        expect(
          advice.placements(limit: 3).map { |placement| placement.key.to_s }
        )
          .to include("A major")
      end
    end
  end
end
