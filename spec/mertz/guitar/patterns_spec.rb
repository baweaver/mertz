# typed: false
# frozen_string_literal: true

module Mertz
  module Guitar
    RSpec.describe Patterns do
      it "makes an arpeggio easier than a tune that jumps about as fast" do
        fast = -> (pitches) {
          notes = Array.new(32) { |index|
            [index * EIGHTH / 2, (index + 1) * EIGHTH / 2, pitches[index % pitches.size]]
          }
          tab_of(notes, octaves: false)
        }
        arpeggio, tune = fast[[48, 52, 55, 60]], fast[[60, 67, 62, 71, 57]]
        expect(Patterns.flowing(arpeggio.steps).size).to be > Patterns.flowing(tune.steps).size
        expect(arpeggio.grade.strain).to be < tune.grade.strain
      end
    end
  end
end
