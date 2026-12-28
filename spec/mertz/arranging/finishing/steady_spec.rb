# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Finishing
      RSpec.describe Steady do
        # The same measure three times, played in another place the second time.
        let(:tab) do
          figure = [60, 59, 60, 57].each_with_index.map { |pitch, beat| [beat * BEAT, pitch] }
          notes = Array.new(3) { |bar|
            figure.map { |tick, pitch| [bar * BAR + tick, bar * BAR + tick + BEAT, pitch] }
          }
          song = blank_song.with(tracks: [notes.flatten(1)])
          elsewhere = {BAR => [[3, 5]], BAR + BEAT => [[3, 4]]}
          converter = Converter.new(song, title: "x", octaves: false)
          converter.tab(tuning: "standard", constraints: Guitar::Constraints.new(exact: elsewhere))
        end

        def places(tab, bar)
          steps = tab.steps.select { |step| step.tick / BAR == bar }
          steps.map { |step| Steady.places(step) }
        end

        it "plays a figure that comes back the same way" do
          expect(places(tab, 1)).not_to eq(places(tab, 0))
          steady = Steady.of(tab)
          expect(places(steady, 1)).to eq(places(steady, 0))
          expect(steady.spans).to eq(tab.spans)
        end

        it "leaves the fingering that gives the hand a rest" do
          allow(Simplifying::Settling).to receive(:needed?) { |one| !one.equal?(tab) }
          expect(Steady.of(tab)).to equal(tab)
        end
      end
    end
  end
end
