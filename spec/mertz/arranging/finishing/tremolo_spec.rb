# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Finishing
      RSpec.describe Tremolo do
        # A bass and two notes of a chord under a tune that lasts two beats.
        let(:notes) do
          [
            [0, 2 * BEAT, 45],
            [0, 2 * BEAT, 76],
            [BEAT / 2, 2 * BEAT, 52],
            [BEAT, 2 * BEAT, 57],
            [2 * BEAT, 4 * BEAT, 40],
            [2 * BEAT, 4 * BEAT, 71]
          ]
        end

        let(:tab) { tab_of(notes, octaves: false) }
        let(:sung) { tab.replaced(tab.steps, lead: {0 => 76, 2 * BEAT => 71}) }

        def fingers(tab)
          tab
            .steps
            .map { |step| step.shape.strings.sort.map { |string| tab.plucks.fetch(step.tick).finger(string) }.join }
            .join
        end

        it "plays a long tune p-a-m-i over the thumb" do
          rolled = Tremolo.new(sung).call
          expect(rolled.steps.size).to eq(32)
          expect(fingers(rolled)).to eq("pami" * 8)
        end

        it "gives the thumb the bass first and then the rest of the chord" do
          thumbs = Tremolo.new(sung).call.steps.each_slice(4).first(4).map { |group| group.first.shape.pitches.first }
          expect(thumbs.first(3)).to eq([45, 52, 57])
        end

        it "takes other patterns, but not any" do
          expect(fingers(Tremolo.new(sung, pattern: "pimi").call)).to start_with("pimipimi")
          expect { Tremolo.new(sung, pattern: "amip") }.to raise_error(Error, /pami/)
        end

        it "leaves a tune alone that is too quick, or has nothing under it" do
          quick = tab_of([[0, 12, 45], [0, 12, 76], [12, 24, 74]], octaves: false)
          quick = quick.replaced(quick.steps, lead: {0 => 76, 12 => 74})
          expect(Tremolo.new(quick).call).to be(quick)

          alone = tab_of([[0, 2 * BEAT, 76]], octaves: false)
          alone = alone.replaced(alone.steps, lead: {0 => 76})
          expect(Tremolo.new(alone).call).to be(alone)
        end

        it "is harder than the tune by itself" do
          expect(Tremolo.new(sung).call.grade.strain).to be > sung.grade.strain
        end
      end
    end
  end
end
