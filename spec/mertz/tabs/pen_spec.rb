# typed: false
# frozen_string_literal: true

module Mertz
  module Tabs
    RSpec.describe Pen do
      it "draws a rest of every length" do
        pen = Pen.new
        pen.new_page
        (NoteValue::BINARY + NoteValue::TRIPLETS).each_with_index { |value, index|
          pen.rest(value, x: 20.0 * index, y: 100.0)
        }
        expect(pen.to_pdf).to start_with("%PDF")
      end

      it "measures words as it prints them" do
        pen = Pen.new
        pen.new_page
        expect(pen.width_of("да", size: 9)).to eq(pen.width_of("da", size: 9))
      end
    end
  end
end
