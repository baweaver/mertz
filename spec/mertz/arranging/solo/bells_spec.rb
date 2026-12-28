# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Solo
      RSpec.describe Bells do
        def note(beat, pitch, beats: 1) = Sounding.new(start: beat * BEAT, stop: (beat + beats) * BEAT, pitch:)

        let(:measures) { Songs::Measure.count([[0, 4, 4]], finish: 4 * BAR) }

        def octaves(notes, tune: [])
          found = described_class.new(notes, tune:, measures:, reach: Reach.new("standard")).octaves
          notes.map { |one| found.fetch([one.start, one.pitch]) }
        end

        it "finds what goes on over a tune, with what comes down to it, and what is high before it" do
          tune = [note(8, 67, beats: 8)]
          before, over, few = [[72, 71, 76, 74], [72, 67, 69, 70], [79, 81]].zip([0, 8, 12]).map { |pitches, from|
            pitches.each_with_index.map { |pitch, at| note(from + at, pitch) }
          }
          found = described_class.in([*before, *over, *few], tune:, measures:)
          expect(found.map(&:last)).to(contain_exactly(72, 76, 74, 72, 67, 69, 70))
        end

        it "keeps both notes of a pair in one octave" do
          pairs = [[84, 87], [80, 84], [84, 87], [80, 84]].each_with_index.flat_map { |pair, at|
            pair.map { |pitch| note(at, pitch) }
          }
          expect(octaves(pairs)).to(eq([-1] * 8))
        end

        it "goes no higher than the fifteenth fret, on the second string for the lower note of a pair" do
          expect(octaves([note(0, 79)])).to(eq([0]))
          expect(octaves([note(0, 76), note(0, 79)])).to(eq([-1, -1]))
        end

        it "stays in its octave though a note or two have no room there, and moves for more" do
          line = -> (high) { Array.new(12) { |at| note(at, at.between?(4, 3 + high) ? 84 : 66) } }
          expect(octaves(line.call(2)).uniq).to(contain_exactly(0, nil))
          expect(octaves(line.call(8)).tally).to(eq({0 => 4, -1 => 8}))
        end

        it "goes where a hand can strike it with the tune" do
          expect(octaves([note(0, 76)], tune: [note(0, 47)])).to(eq([-1]))
          expect(octaves([note(1, 76)], tune: [note(0, 47, beats: 4)])).to(eq([0]))
        end
      end
    end
  end
end
