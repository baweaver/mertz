# typed: false
# frozen_string_literal: true

module Mertz
  module Voices
    RSpec.describe StillTop do
      # Notes of one length after each other, from the start of a measure.
      def line(*pitches, from: 0, every: EIGHTH)
        pitches.each_with_index.map { |pitch, at| [from + at * every, from + (at + 1) * every, pitch] }
      end

      # The same chord after each beat of some measures.
      def chords(top, measures: 2)
        Array.new(measures * 4) { |at| [at * BEAT + EIGHTH, (at + 1) * BEAT, top] }
      end

      def passages(*parts)
        finish = parts.flatten(1).map { |_, stop, _| stop }.max
        measures = Songs::Measure.count([[0, 4, 4]], finish:, pickup: 0)
        described_class.new(parts, measures:).call
      end

      let(:tune) { line(50, 49, 50, 52, 54, 55, 57, 59, 59, 57, 55, 54, 52, 54, 55, 57) }

      it "finds a tune in the left hand under a chord that is struck again and again" do
        expect(passages(chords(67), tune)).to eq([[0...2 * BAR, 1]])
      end

      it "tells what the other hand plays there" do
        measures = Songs::Measure.count([[0, 4, 4]], finish: 2 * BAR, pickup: 0)
        others = described_class.new([chords(67), tune], measures:).others
        expect(others).to eq(chords(67).to_set { |start, _, pitch| [start, pitch] })
      end

      it "finds one under a note that is held" do
        later = tune.map { |start, stop, pitch| [start + BAR, stop + BAR, pitch] }
        expect(passages([[0, 3 * BAR, 74]], later)).to eq([[BAR...3 * BAR, 1]])
      end

      it "leaves the tune on top if that moves" do
        above = line(67, 69, 71, 72, 74, 72, 71, 69, 67, 69, 71, 72, 74, 72, 71, 69)
        expect(passages(above, tune)).to be_empty
      end

      it "leaves a tune on top that repeats its phrase, since it goes by step" do
        phrase = [72, 71, 72, 71, 72, 71, 72, 71]
        expect(passages(line(*phrase, *phrase), tune)).to be_empty
      end

      {
        "a broken chord" => [55, 59, 62, 59] * 4,
        "a figure that is wider than a voice" => [43, 57, 59, 60] * 4,
        "a trill" => [50, 52] * 8
      }.each do |name, pitches|
        it "takes no tune from #{name}" do
          expect(passages(chords(67), line(*pitches))).to be_empty
        end
      end

      it "takes no bass for a tune" do
        expect(passages(chords(67), line(43, 45, 47, 48, every: 2 * BEAT))).to be_empty
      end

      it "takes nothing for one that is only there for a measure" do
        expect(passages(chords(67, measures: 1), tune.first(8))).to be_empty
      end
    end
  end
end
