# typed: false
# frozen_string_literal: true

module Mertz
  module Judging
    RSpec.describe Proofreader do
      # A measure of quarter notes, one for each pitch.
      def measure(number, pitches)
        pitches.each_with_index.map do |pitch, beat|
          start = (number - 1) * BAR + beat * BEAT
          [start, start + BEAT, pitch]
        end
      end

      def doubts(notes, **)
        Proofreader.new(Songs::Midi.read(midi_of(notes)), **).doubts.map { |doubt|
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
        found = doubts([[0, 48, 60], [192, 240, 60], [192, 240, 61]], pickup: 1)
        expect(found.map(&:first)).to eq([1, 1])
      end
    end
  end
end
