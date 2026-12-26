# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    RSpec.describe Contour do
      let(:tab) {
        JSON.parse(
          TabData.new(tab_of([[0, 48, 60], [0, 96, 45], [48, 96, 64], [192, 240, 67]])).to_s,
          symbolize_names: true
        )
      }
      let(:versions) { ["A <close>", "B"].map { |name| described_class::Version.new(name:, tab:) } }

      it "draws each tab above the next, with the notes in their places" do
        picture = REXML::Document.new(described_class.new(versions).to_s)
        expect(picture.get_elements("//text").map(&:text)).to(include("A <close>", "B", "1", "2"))
        expect(picture.get_elements("//rect").size).to(eq(1 + 2 * 4))
      end

      it "goes by data that says what to shape the music by" do
        expect(tab[:shape][:character]).to(match(/bright|mellow|stormy|somber/))
        expect(tab[:shape][:phrases]).to(start_with(0))
      end

      it "shows only the measures that are asked for" do
        picture = REXML::Document.new(described_class.new(versions, measures: 2..2).to_s)
        expect(picture.get_elements("//rect").size).to(eq(1 + 2))
        expect { described_class.new(versions, measures: 9..9) }.to(raise_error(Error, /no notes/))
      end
    end
  end
end
