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

        it "plays tremolo, and not for beginners" do
          finish = described_class.new(tremolo: "pami")
          expect(finish.call(tab).steps.size).to(be > tab.steps.size)
          expect(finish.call(tab, easy: true).steps.size).to(eq(tab.steps.size))
        end
      end
    end
  end
end
