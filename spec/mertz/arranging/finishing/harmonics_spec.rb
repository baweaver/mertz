# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Finishing
      RSpec.describe Harmonics do
        def with_harmonics(notes) = Harmonics.new(tab_of(notes, octaves: false)).call

        def label(tab)
          step = tab.steps.first
          place = step.shape.places.max
          [Guitar::Hand::STRINGS - place[1], tab.fret_label(place, tick: step.tick)]
        end

        it "plays a slow, high note as a natural harmonic" do
          tab = with_harmonics([[0, 96, 76]])
          expect(tab.markings.harmonics).to eq([[0, 76]].to_set)
          expect(tab.steps.first.shape.pitches).to eq([76])
          expect(label(tab)).to eq([1, "<12>"])
          expect(tab.musicxml).to include("<natural/>")
        end

        it "finds high notes on the seventh fret" do
          expect(label(with_harmonics([[0, 96, 78]]))).to eq([2, "<7>"])
        end

        it "holds a fret for a note that no open string has" do
          tab = with_harmonics([[0, 96, 81]])
          expect(label(tab)).to eq([1, "5<17>"])
          expect(tab.musicxml).to include("<artificial/>")
        end

        it "leaves quick and low notes alone" do
          expect(with_harmonics([[0, 12, 83]]).markings.harmonics).to be_empty
          expect(with_harmonics([[0, 96, 64]]).markings.harmonics).to be_empty
        end
      end
    end
  end
end
