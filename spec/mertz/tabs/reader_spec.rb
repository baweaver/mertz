# typed: false
# frozen_string_literal: true

module Mertz
  module Tabs
    # Six rows of tab, from the highest string down.
    TAB = <<~TEXT
      Romance

      E|--0-----3--|
      B|--1-----0--|
      G|--0--------|
      D|--2-----0--|
      A|--3--------|
      E|--------3--|

      Play it slowly - very slowly.

      ---12--------|
      --1----------|
      -------------|
      -------------|
      ---------0---|
      -------------|
    TEXT

    RSpec.describe Reader do
      def onsets(text) = Reader.new(text).onsets

      it "reads the pitch, string and fret of every note" do
        chord = [[64, 5, 0], [60, 4, 1], [55, 3, 0], [52, 2, 2], [48, 1, 3]]
        expect(onsets(TAB).first).to eq(chord)
      end

      it "reads every system and nothing else" do
        expect(onsets(TAB).map(&:size)).to eq([5, 4, 2, 1])
      end

      it "takes a fret of two digits as one note, struck with the column beside it" do
        expect(onsets(TAB)[2]).to eq([[60, 4, 1], [76, 5, 12]])
      end

      it "lowers the sixth string when the tab names it D" do
        dropped = TAB.gsub(/^E\|--------3/, "D|--------3")
        expect(onsets(dropped)[1].last).to eq([41, 0, 3])
      end

      it "reads files that aren't in UTF-8" do
        in_folder do |folder|
          path = File.join(folder, "tab.txt")
          File.binwrite(path, "Malague\xF1a\n#{TAB}".b)
          expect(Reader.read(path).size).to eq(4)
        end
      end
    end
  end
end
