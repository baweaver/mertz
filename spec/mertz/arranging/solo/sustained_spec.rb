# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Solo
      RSpec.describe Solo::Sustained do
        let(:measures) { Songs::Measure.count([[0, 4, 4]], finish: 384) }

        def chord(start, *pitches) = pitches.map { |pitch| Solo::Sounding.new(start:, stop: start + 48, pitch:) }

        def struck(played, tune: [])
          described_class.new(played, tune:, measures:).call.group_by(&:start).transform_values { |notes|
            notes.map(&:pitch)
          }
        end

        it "strikes a chord once in a measure, and lets its bass go on" do
          played = Array.new(8) { |beat| chord(beat * 48, 64, 60, 55, 40) }.flatten
          whole, bass = [64, 60, 55, 40], [40]
          expect(struck(played).values).to(eq([whole, bass, bass, bass, whole, bass, bass, bass]))
        end

        it "keeps the pulse in the top note if there is no bass, but not under a note of the tune" do
          played = Array.new(4) { |beat| chord(beat * 48, 67, 64, 60) }.flatten
          expect(struck(played, tune: chord(96, 76))).to(eq(0 => [67, 64, 60], 48 => [67], 144 => [67]))
        end

        it "lets the chord ring for as long as it was repeated" do
          played = Array.new(4) { |beat| chord(beat * 48, 67, 64, 60) }.flatten
          first = described_class.new(played, tune: [], measures:).call.find { |note|
            note.start.zero? && note.pitch == 60
          }
          expect(first.stop).to(eq(192))
        end

        it "leaves broken chords and chords that change alone" do
          broken = [60, 64, 67, 64, 60, 64, 67, 64].each_with_index.flat_map { |pitch, at| chord(at * 24, pitch) }
          changing = [chord(0, 64, 60), chord(48, 65, 60)].flatten
          expect(struck(broken).size).to(eq(8))
          expect(struck(changing)).to(eq(0 => [64, 60], 48 => [65, 60]))
        end
      end
    end
  end
end
