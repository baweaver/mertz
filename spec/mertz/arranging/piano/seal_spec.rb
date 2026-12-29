# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Piano
      RSpec.describe Seal do
        let(:sealed) { described_class.on("title: x\n\ntuning: standard\n") }

        it "is whole until something in the plan changes" do
          expect(described_class.whole?(sealed)).to be(true)
          expect(described_class.whole?(sealed.sub("standard", "drop-d"))).to be(false)
          expect(described_class.whole?("#{sealed}difficulty: 4\n")).to be(false)
          expect(described_class.whole?("title: x\n")).to be(false)
        end

        it "doesn't mind other line ends" do
          expect(described_class.whole?(sealed.gsub("\n", "\r\n"))).to be(true)
        end

        it "leaves a plan that can be read" do
          expect(YAML.safe_load(sealed)).to eq({"title" => "x", "tuning" => "standard"})
        end
      end
    end
  end
end
