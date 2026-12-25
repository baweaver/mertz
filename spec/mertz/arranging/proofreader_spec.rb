# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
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

    RSpec.describe TabReader do
      def onsets(text) = TabReader.new(text).onsets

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
          expect(TabReader.read(path).size).to eq(4)
        end
      end
    end

    RSpec.describe Differences do
      def between(ours, theirs)
        Differences.between(ours, theirs).map { |mine, other| [mine.to_a, other.to_a] }
      end

      it "finds a note that was swapped for another" do
        expect(between([1, 2, 3, 4], [1, 2, 9, 4])).to eq([[[2], [2]]])
      end

      it "ignores notes that only one side has" do
        expect(between([1, 2, 3], [1, 2, 7, 8, 3])).to be_empty
      end

      it "takes two lines with nothing in common as one difference" do
        expect(between([1, 2], [3])).to eq([[[0, 1], [0]]])
      end
    end

    RSpec.describe Proofreader do
      # A measure of quarter notes, one for each pitch.
      def measure(number, pitches)
        pitches.each_with_index.map do |pitch, beat|
          start = (number - 1) * BAR + beat * BEAT
          [start, start + BEAT, pitch]
        end
      end

      def doubts(notes, **)
        Proofreader.new(Midi.read(midi_of(notes)), **).doubts.map { |doubt|
          [doubt.measure, doubt.name, doubt.kind, doubt.reason]
        }
      end

      it "finds notes that grind against each other" do
        expect(doubts([[0, 48, 60], [0, 48, 61], [48, 96, 67]])).to(
          eq(
            [[1, "C4", :clash, "against C#4"], [1, "C#4", :clash, "against C4"]]
          )
        )
      end

      it "finds a note that is foreign to the measures around it" do
        notes = measure(1, [60, 64, 67, 64]) + measure(2, [60, 63, 67, 64])
        expect(doubts(notes)).to include([2, "D#4", :stray, "only one of its kind nearby"])
      end

      it "finds a measure that is a semitone off from one like it" do
        notes = measure(1, [60, 64, 67, 72]) + measure(2, [60, 63, 67, 72])
        expect(doubts(notes)).to(
          include(
            [1, "E4", :parallel, "melody: bar 2 has D#4"],
            [2, "D#4", :parallel, "melody: bar 1 has E4"]
          )
        )
      end

      it "leaves measures alone that differ by more than semitones" do
        notes = measure(1, [60, 64, 67, 72]) + measure(2, [60, 62, 67, 72])
        expect(doubts(notes)).to be_empty
      end

      it "compares the notes with someone else's tab" do
        theirs = [[[60, 4, 1]], [[65, 5, 1]], [[67, 5, 3]]]
        notes = measure(1, [60, 64, 67])
        expect(doubts(notes, theirs:)).to eq([[1, "E4", :tab, "the other tab has F4"]])
      end

      it "counts measures from a pickup" do
        found = doubts([[0, 48, 60], [48, 96, 60], [48, 96, 61]], pickup: 1)
        expect(found.map(&:first)).to eq([1, 1])
      end
    end
  end
end
