# typed: false
# frozen_string_literal: true

module Mertz
  module Grading
    RSpec.describe Learning do
      # Each measure is a list of [string, fret], one to a beat.
      def tab(*measures)
        exact = measures
          .each_with_index
          .flat_map { |measure, bar|
            measure.each_with_index.map { |place, beat| [bar * BAR + beat * BEAT, [place]] }
          }
          .to_h
        notes = exact.map { |tick, ((string, fret))|
          [tick, tick + BEAT, TabHelpers::STANDARD[string] + fret]
        }
        converter = Arranging::Converter.new(blank_song.with(tracks: [notes]), title: "x", octaves: false)
        converter.tab(tuning: "standard", constraints: Guitar::Constraints.new(exact:))
      end

      def learned(*measures) = Learning.new(tab(*measures)).notes

      # Four notes that no one grip covers, and that aren't a scale.
      let(:tune) { [[4, 1], [4, 6], [4, 3], [5, 3]] }

      it "counts a repeat only once" do
        expect(learned(tune, tune, tune)).to eq(learned(tune))
      end

      it "counts a small change and the same shape moved for little" do
        changed = [[4, 1], [4, 6], [4, 3], [5, 5]]
        up = tune.map { |string, fret| [string, fret + 2] }
        across = tune.map { |string, fret| [string - 1, fret] }
        other = [[3, 5], [5, 8], [3, 9], [4, 5]]
        once = learned(tune)
        [changed, up, across].each do |measure|
          expect(learned(tune, measure)).to be_between(once, 1.5 * once).exclusive
        end

        expect(learned(tune, other)).to be > 1.7 * once
      end

      it "counts an arpeggio as its grip, and a scale for less than its notes" do
        arpeggio = [[1, 3], [2, 2], [4, 1], [2, 2]]
        scale = [[4, 1], [4, 3], [4, 5], [4, 6]]
        expect(learned(arpeggio)).to be < learned(tune)
        expect(learned(scale)).to be < learned(tune)
      end
    end
  end
end
