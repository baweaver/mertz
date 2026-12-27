# typed: false
# frozen_string_literal: true

module Mertz
  module Grading
    RSpec.describe Spikes do
      it "says where a tab suddenly gets harder" do
        leap = [[41, 48, 53], [74, 78, 81]]
        notes = Array.new(20) { |bar|
          next [[bar * BAR, (bar + 1) * BAR, 57]] unless (10..12).cover?(bar)

          Array
            .new(16) { |index|
              leap[index % 2].map { |pitch| [bar * BAR + index * 12, bar * BAR + index * 12 + 12, pitch] }
            }
            .flatten(1)
        }
        spikes = Spikes.of(tab_of(notes.flatten(1), octaves: false))
        expect(spikes.places.size).to eq(1)
        expect(spikes.places.first).to cover(11..13)
        expect(spikes.to_s_or_nil).to match(/Jumps from difficulty \d+ to \d+ at measures/)
      end

      it "says nothing of an even one" do
        even = Array.new(8) { |bar| [bar * BAR, (bar + 1) * BAR, 57 + bar % 2] }
        expect(Spikes.of(tab_of(even)).to_s_or_nil).to be_nil
      end
    end
  end
end
