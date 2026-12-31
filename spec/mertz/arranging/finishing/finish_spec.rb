# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Finishing
      RSpec.describe Finish do
        # Four long notes over a bass.
        let(:tab) {
          starts = (0...4).map { |bar| bar * BAR }
          song = blank_song.with(
            tracks: [starts.flat_map { |start| [[start, start + BAR, 45], [start, start + BAR, 69]] }]
          )
          markings = Tabs::Markings.new(lead: starts.to_h { |start| [start, 69] })
          Converter.new(song, title: "study", octaves: false).tab(tuning: "standard", markings:)
        }

        it "changes no note unless it is asked to" do
          expect(described_class.new.call(tab).steps.map { |step| step.ends }).to(eq(tab.steps.map(&:ends)))
        end

        # As in Gounod's Ave Maria: C5 at the eighth fret and E5 at the twelfth, in sixteenths.
        it "plays on other strings what no hand gets to, though it is played as it was written" do
          places = [[4, 8], [5, 8], [5, 12]].cycle.first(9)
          exact = places.each_with_index.to_h { |place, at| [at * 12, [place]] }
          pitches = {[4, 8] => 67, [5, 8] => 72, [5, 12] => 76}
          notes = places.each_with_index.map { |place, at| [at * 12, at * 12 + 12, pitches[place]] }
          song = blank_song.with(tracks: [notes], tempos: [[0.0, 80.0]])
          constraints = Guitar::Constraints.new(exact:)
          far = Converter.new(song, title: "x", octaves: false).tab(tuning: "standard", constraints:)
          near = described_class.new.call(far)
          expect([far, near].map { |tab| Jumps.any?(tab) }).to(eq([true, false]))
          expect(near.spans.map(&:last)).to(eq(far.spans.map(&:last)))
        end

        it "gives music that stays as it was written fingers that don't hop, and changes nothing else" do
          places = [[4, 5], [3, 5], [4, 6], [3, 7]]
          exact = places.each_with_index.to_h { |place, at| [at * EIGHTH, [place]] }
          notes = [64, 60, 65, 62].each_with_index.map { |pitch, at| [at * EIGHTH, (at + 1) * EIGHTH, pitch] }
          song = blank_song.with(tracks: [notes])
          constraints = Guitar::Constraints.new(exact:)
          before = Converter.new(song, title: "x", octaves: false).tab(tuning: "standard", constraints:)
          after = described_class.new.call(before)
          expect(after.steps.map { |step| [step.ends, step.shape.places] })
            .to(eq(before.steps.map { |step| [step.ends, step.shape.places] }))
          expect(after.steps.flat_map { |step| step.shape.fingers.values }.uniq.size).to(be > 2)
        end

        it "plays tremolo, and not for beginners" do
          finish = described_class.new(tremolo: "pami")
          expect(finish.call(tab).steps.size).to(be > tab.steps.size)
          expect(finish.call(tab, easy: true).steps.size).to(eq(tab.steps.size))
        end
      end
    end
  end
end
