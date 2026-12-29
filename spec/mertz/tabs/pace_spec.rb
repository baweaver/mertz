# typed: false
# frozen_string_literal: true

module Mertz
  module Tabs
    RSpec.describe Pace do
      # One note a second, on every beat of so many measures.
      def tab(measures, tempos: [[0.0, 60.0]])
        notes = Array.new(measures * 4) { |beat| [beat * BEAT, beat * BEAT + BEAT, 60 + beat % 3] }
        Arranging::Converter.call(blank_song.with(tracks: [notes], tempos:), title: "x", tuning: "standard")
      end

      def beats(tab, count)
        pace = described_class.new([tab])
        Array.new(count + 1) { |beat| pace.seconds_at(beat * BEAT) }.each_cons(2).map { |one, other| other - one }
      end

      it "keeps time until the last measure and then slows down, more and more" do
        lengths = beats(tab(8), 32)
        expect(lengths.first(27)).to all(be_within(1e-6).of(1))
        slowing = lengths.last(5)
        expect(slowing).to eq(slowing.sort)
        expect(slowing.last).to be_within(1e-6).of(1 / Pace::SLOWEST)
      end

      it "leaves a piece alone that is short, or slows down by itself" do
        expect(beats(tab(4), 16)).to all(be_within(1e-6).of(1))
        slower = beats(tab(8, tempos: [[0.0, 60.0], [(7 * BAR).to_f, 30.0]]), 32)
        expect(slower.last(4)).to all(be_within(1e-6).of(2))
      end
    end
  end
end
