# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Finishing
      RSpec.describe Ringing do
        # One measure: notes of an eighth at each beat, on the [string, fret] that is asked for.
        def ends_of(*places, lengths: [BEAT / 2] * places.size)
          tuning = Guitar::Fretboard.parse_tuning("standard")
          notes = places.each_with_index.map { |(string, fret), beat|
            [beat * BEAT, beat * BEAT + lengths[beat], tuning[string] + fret]
          }
          exact = places.each_with_index.to_h { |place, beat| [beat * BEAT, [place]] }
          converter = Converter.new(blank_song.with(tracks: [notes]), title: "x", octaves: false)
          tab = converter.tab(tuning: "standard", constraints: Guitar::Constraints.new(exact:))
          Ringing.of(tab.replaced(tab.steps, lead: {})).steps.map { |step| step.ends.values.first }
        end

        let(:whole) { [BEAT] * 4 }

        it "lets a note ring until the measure ends" do
          expect(ends_of([1, 3], [2, 2], [3, 0], [4, 1], lengths: whole)).to(eq([BAR] * 4))
        end

        it "ends it where its string is struck again" do
          expect(ends_of([1, 3], [2, 2], [1, 2], [3, 0], lengths: whole).first).to(eq(2 * BEAT))
        end

        it "ends it where the hand moves away, but not an open string" do
          expect(ends_of([1, 3], [3, 0], [4, 10], [5, 10], lengths: whole).first(2)).to(eq([2 * BEAT, BAR]))
        end

        it "ends it where a note a half step away is struck" do
          expect(ends_of([4, 0], [3, 7], [2, 5], [3, 0], lengths: whole).first).to(eq(BEAT * 4))
          expect(ends_of([4, 1], [3, 4], [2, 2], [3, 0], lengths: whole).first).to(eq(BEAT))
        end

        it "stays dry where the bass walks" do
          expect(ends_of([0, 5], [0, 3], [0, 1], [1, 3], lengths: whole)).to(
            eq([1, 2, 3, 4].map { |beat| beat * BEAT })
          )
        end

        it "doesn't ring into a silence that is written" do
          expect(ends_of([1, 3], [2, 2], [3, 0], [4, 1])).to(eq([1, 3, 5, 7].map { |half| half * BEAT / 2 }))
        end
      end
    end
  end
end
