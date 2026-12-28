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

        # What is left of a chord on every beat of two measures, with the first of them at a level.
        def left_of(chord, level:, down: 0)
          tab = tab_of((0...8).flat_map { |beat| chord.map { |pitch| [beat * BEAT, beat * BEAT + BEAT, pitch] } })
          shedding = described_class.new(
            tab,
            allowance: Allowance.new(tab, ceiling: 10, highlights: []),
            keep_height: true
          )
          tab.measures.each { |measure| shedding.levels[measure] = level }
          shedding.call(down:).group_by(&:start).transform_values { |notes| notes.map(&:pitch).sort }
        end

        it "puts nothing under the bass when the tune goes down an octave" do
          expect(left_of([45, 55, 64], level: 0, down: OCTAVE)[0]).to(eq([45, 52]))
        end

        it "takes whatever a measure begins with for a bass, however high" do
          expect(left_of([55, 62, 71], level: described_class::INNER).values_at(0, BEAT)).to(eq([[55, 71], [71]]))
        end

        it "keeps a third that comes back, and the one of the last chord for good" do
          expect(left_of([40, 55, 64], level: described_class::DOUBLINGS)[BEAT]).to(eq([40, 55, 64]))
          expect(left_of([45, 60, 64], level: described_class::INNER).values_at(0, 7 * BEAT)).to(
            eq([[45, 64], [45, 60, 64]])
          )
        end

        it "lets a third stand on E3, and none lower than D3" do
          expect(left_of([52, 55, 64], level: 0)[0]).to(eq([52, 55, 64]))
          expect(left_of([45, 48, 64], level: 0)[0]).to(eq([45, 64]))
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
