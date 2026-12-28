# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Simplifying
      RSpec.describe Shedding do
        # A bass, a chord and a tune on every beat of two measures.
        let(:tab) {
          tab_of(
            (0...8).flat_map { |beat| [45, 52, 57, 64].map { |pitch| [beat * BEAT, beat * BEAT + BEAT, pitch] } }
          )
        }
        let(:shedding) {
          described_class.new(tab, allowance: Allowance.new(tab, ceiling: 10, highlights: []), keep_height: true)
        }

        def pitches = shedding.call(down: 0).group_by(&:start).transform_values { |notes| notes.map(&:pitch).sort }

        it "keeps everything until a measure has a level" do
          expect(shedding.call(down: 0).size).to(eq(shedding.total))
        end

        it "takes the highest note of each beat for the tune, counted from the barline" do
          pitches = [64, 67, 60, 69, 62, 71, 64]
          notes = pitches.each_with_index.map { |pitch, at| [at * EIGHTH, at * EIGHTH + EIGHTH, pitch] }
          late = blank_song.with(tracks: [notes]).with_pickup(0.5)
          tab = Converter.new(late, title: "x", octaves: false).tab(tuning: "standard")
          shedding = described_class.new(
            tab,
            allowance: Allowance.new(tab, ceiling: 10, highlights: []),
            keep_height: true
          )
          expect(shedding.send(:tops).values).to(eq([64, 67, 69, 71]))
        end

        it "sheds the inner notes of that measure and then its bass, and never the tune" do
          first = tab.measures.first
          shedding.levels[first] = described_class::INNER
          expect(pitches.values_at(0, 4 * BEAT)).to(eq([[45, 64], [45, 52, 57, 64]]))

          shedding.levels[first] = described_class::BASS_AFTER_FIRST
          expect(pitches.values_at(0, BEAT)).to(eq([[45, 64], [64]]))

          shedding.restore
          expect(shedding.levels).to(be_empty)
        end
      end
    end
  end
end
