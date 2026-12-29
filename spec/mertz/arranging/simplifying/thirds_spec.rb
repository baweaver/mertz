# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Simplifying
      RSpec.describe Thirds do
        # Pitches as notes of one beat each, a beat after another.
        def beats(*chords)
          chords.each_with_index.flat_map { |pitches, at|
            pitches.map { |pitch| [at * BEAT, (at + 1) * BEAT, pitch] }
          }
        end

        def pitches(tab) = tab.steps.map { |step| step.shape.pitches.sort }

        def with_thirds(left, music) = described_class.new(tab_of(beats(*left)), notes: beats(*music)).call

        it "plays a lost third on an open string" do
          # G2 and G4 with B3 between them.
          expect(pitches(with_thirds([[43, 67]], [[43, 50, 59, 67]]))).to eq([[43, 59, 67]])
        end

        it "plays it an octave from where it was if it fits there" do
          expect(pitches(with_thirds([[43, 67]], [[43, 62, 67, 71]]))).to eq([[43, 59, 67]])
        end

        it "plays one that lies under the hand" do
          # A minor over A2, with a finger on E3 already.
          around = [[43, 59, 67]] * 24
          found = with_thirds([*around, [45, 52, 64]], [*around, [45, 52, 60, 64]])
          expect(pitches(found).last).to eq([45, 52, 60, 64])
        end

        it "adds none that isn't in the music, and nothing to a chord that has its third" do
          bare, whole = [[43, 67]], [[43, 59, 67]]
          expect(pitches(with_thirds(bare, [[43, 50, 67]]))).to eq(bare)
          expect(pitches(with_thirds(whole, [[43, 50, 59, 67]]))).to eq(whole)
        end

        it "waits until the music has it" do
          music = [[0, BEAT, 43], [0, BEAT, 50], [0, BEAT, 67], [EIGHTH, BEAT, 59]]
          left = [[0, BEAT, 43], [0, EIGHTH, 67], [EIGHTH, BEAT, 67]]
          expect(pitches(described_class.new(tab_of(left), notes: music).call)).to eq([[43, 67], [59, 67]])
        end
      end
    end
  end
end
