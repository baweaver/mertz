# typed: false
# frozen_string_literal: true

module Mertz
  module Voices
    RSpec.describe LeadVoice do
      let(:measures) { Songs::Measure.count([[0, 4, 4]], finish: 768) }

      # A tune in quarters, and chords in eighths that come back to the same notes.
      let(:tune) {
        [67, 69, 71, 72, 71, 69, 67, 69].each_with_index.map { |pitch, at| [at * 48, at * 48 + 48, pitch] }
      }

      def chords(*pitches, count: 16)
        Array.new(count) { |at| pitches.map { |pitch| [at * 24, at * 24 + 24, pitch] } }.flatten(1)
      end

      def found(*notes) = described_class.new(notes.sort, measures:).call

      it "finds a tune over chords" do
        expect(found(*tune, *chords(48, 55, 60))).to(eq(tune))
      end

      it "finds a tune under chords, where it isn't the highest" do
        expect(found(*tune, *chords(79, 84))).to(eq(tune))
      end

      it "waits while the tune rests" do
        rest = tune.reject { |start, _, _| start.between?(96, 191) }
        expect(found(*rest, *chords(48, 55, 60))).to(eq(rest))
      end

      it "keeps every note of a quick scale" do
        scale = ([72, 74, 76, 77, 79, 77, 76, 74] * 4).each_with_index.map { |pitch, at|
          [at * 12, at * 12 + 12, pitch]
        }
        expect(found(*scale, *chords(40, 52, 59))).to(eq(scale))
      end

      it "takes one note at a time" do
        starts = found(*tune, *chords(48, 55, 60, 64)).map(&:first)
        expect(starts).to(eq(starts.uniq))
      end

      it "listens to what else is known about a note" do
        two = [[0, 48, 60], [0, 48, 64]]
        expect(described_class.new(two, measures:, bonus: [9.0, 0.0]).call).to(eq([[0, 48, 60]]))
      end

      # When nothing tells lines apart, the choice can't depend on how a system sorts.
      it "takes the first of lines that are worth the same" do
        voice = described_class.new(chords(48, 52, 55, 60, 64, 67, count: 4), measures:)
        expect(voice.line(described_class::WEIGHTS.map { 0.0 })).to(eq([0, 6, 12, 18]))
      end

      it "has nothing to find without notes" do
        expect(found).to(be_empty)
      end
    end
  end
end
