# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Piano
      RSpec.describe SteadyOctaves do
        # Quarter notes, with one that is short and followed by a rest before the note at breath.
        def steady(breath: nil)
          notes = Array.new(100) { |at| [at * BEAT, (at + 1) * BEAT, 72 + at % 3] }
          notes[breath - 2, 2] = [[(breath - 2) * BEAT, (breath - 2) * BEAT + EIGHTH, 72]] if breath
          described_class.new(notes, measures: blank_song.with(tracks: [notes]).measures)
        end

        # Stretches of so many quarter notes, and the octave that each would like.
        def octaves(*wishes, breath: nil, new_texture: false)
          start = 0
          parts = wishes.map { |moments, octave|
            part = SteadyOctaves::Part.new(start: start * BEAT, moments:, octave:, new_texture:)
            start += moments
            part
          }
          steady(breath:).call(parts)
        end

        it "takes a short stretch along with those around it" do
          expect(octaves([40, -1], [8, 0], [40, -1])).to eq([-1, -1, -1])
          expect(octaves([40, 0], [8, -1], [40, 0])).to eq([0, 0, 0])
        end

        it "lets a long one have the octave that suits it" do
          expect(octaves([49, 0], [51, -1])).to eq([0, -1])
        end

        it "changes sooner where the tune breathes" do
          expect(octaves([50, 0], [30, -1])).to eq([0, 0])
          expect(octaves([50, 0], [30, -1], breath: 50)).to eq([0, -1])
        end

        it "changes at once where the texture does" do
          expect(octaves([40, 0], [2, -1], [40, 0], new_texture: true)).to eq([0, -1, 0])
        end
      end
    end
  end
end
