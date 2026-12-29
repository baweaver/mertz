# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Simplifying
      RSpec.describe Density do
        # Four measures with a chord on every eighth note, in two grips that share no finger, under a tune.
        let(:grips) { [[45, 57, 60, 65], [47, 56, 62, 68]] }

        def tab(bpm:, lead: true, chords: grips)
          notes = Array.new(32) { |at|
            chords[at % chords.size].map { |pitch| [at * EIGHTH, at * EIGHTH + EIGHTH, pitch] }
          }
          top = lead ? notes.to_h { |struck| [struck.first.first, struck.map(&:last).max] } : {}
          Converter
            .new(blank_song.with(tracks: [notes.flatten(1)], tempos: [[0.0, bpm]]), title: "x", octaves: false)
            .tab(tuning: "standard", markings: Tabs::Markings.new(lead: top))
        end

        def implied(**) = described_class.new(tab(**)).implied

        it "has time for fewer grips the faster it goes" do
          counts = [20.0, 60.0, 120.0, 180.0].map { |bpm| implied(bpm:).size }
          expect(counts).to eq(counts.sort)
          expect(counts.first).to eq(0)
          expect(counts.last).to be > 24
          speeds = [1.0, 4.5, 5.5, 6.5, 20.0]
          expect(speeds.map { |speed| described_class.grips(speed).round(2) }).to eq([0.9, 0.9, 0.63, 0.36, 0.2])
        end

        it "takes the grips off the beat before those on it, and the first of a measure last" do
          left = (0...31).map { |at| at * EIGHTH } - implied(bpm: 60.0).to_a
          expect(left).to include(0, BAR, 2 * BAR, 3 * BAR)
          expect(left).to all(satisfy { |tick| (tick % BEAT).zero? })
        end

        it "counts no chord that the hand holds already" do
          expect(implied(bpm: 180.0, chords: grips.first(1))).to be_empty
        end

        it "leaves music alone whose tune nobody knows" do
          expect(implied(bpm: 180.0, lead: false)).to be_empty
        end

        it "leaves the tune, the first basses and the rhythm in a version for hands" do
          fast = tab(bpm: 120.0)
          light = Simplifier.new(fast, ceiling: 10).implied
          expect(light.markings.lead).to eq(fast.markings.lead)
          expect(light.steps.map(&:tick)).to eq(fast.steps.map(&:tick))
          firsts = light.steps.select { |step| (step.tick % BAR).zero? }.map { |step| step.ends.keys.min }
          expect(firsts).to all(be < 48)
          expect(light.spans.size).to be < fast.spans.size
          expect(light.shed).to eq(fast.spans.size - light.spans.size)
          slow = tab(bpm: 20.0)
          expect(Simplifier.new(slow, ceiling: 10).implied).to be(slow)
        end

        it "implies a chord by its third where the tune is silent" do
          notes = (0...16).flat_map { |at|
            under = [[52, 55, 60], [53, 57, 62]][at % 2]
            [
              [at * EIGHTH * 2, at * EIGHTH * 2 + EIGHTH, 45],
              *under.map { |pitch| [(at * 2 + 1) * EIGHTH, (at * 2 + 2) * EIGHTH, pitch] }
            ]
          }
          song = blank_song.with(tracks: [notes], tempos: [[0.0, 200.0]])
          full = Converter
            .new(song, title: "x", octaves: false)
            .tab(tuning: "standard", markings: Tabs::Markings.new(lead: {0 => 45}))
          weak = Simplifier.new(full, ceiling: 10).implied.steps.select { |step| step.tick % BEAT == EIGHTH }
          expect(weak.map { |step| step.shape.frets.size }.min).to eq(1)
          expect(weak.map { |step| step.ends.keys.max }.uniq).to include(60)
        end
      end
    end
  end
end
