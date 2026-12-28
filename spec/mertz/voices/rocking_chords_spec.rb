# typed: false
# frozen_string_literal: true

module Mertz
  module Voices
    RSpec.describe RockingChords do
      # The middle of Rachmaninoff's Élégie, Op. 3 No. 1, measures 41 to 44: what the right hand rocks between in each
      # half measure, and what the left hand sings, as where it starts, how long it is and its pitch.
      let(:pairs) {
        [
          [[75, 70], [73, 66]],
          [[80, 73], [78, 70]],
          [[75, 70], [73, 66]],
          [[73, 66], [71, 63]],
          [[71, 68], [70, 63]],
          [[70, 62], [68, 58]],
          [[70, 62], [68, 58]],
          [[70, 63], [66, 58]]
        ]
      }
      let(:right) {
        pairs.flat_map { |pair| pair * 2 }.each_with_index.flat_map { |chord, at|
          chord.map { |pitch| [at * 24, at * 24 + 24, pitch] }
        }
      }
      let(:left) {
        [
          [0, 48, 42],
          [48, 48, 49],
          [96, 192, 58],
          [288, 48, 56],
          [336, 48, 51],
          [384, 96, 54],
          [480, 192, 53],
          [672, 48, 51],
          [720, 48, 46]
        ].map { |start, length, pitch| [start, start + length, pitch] }
      }

      def tune_of(*tracks)
        song = Songs::Midi::Song.new(tracks:, tempos: [[0.0, 90.0]], meters: [[0, 4, 4]], keys: [[0.0, 0]])
        FoundTune.split(song).tracks.first
      end

      it "leaves the tune to the hand under it" do
        expect(tune_of(right, left)).to(eq(left))
        expect(BrokenChords.in([*right, *left].sort)).to(eq(right.to_set { |start, _, pitch| [start, pitch] }))
      end

      it "goes on where the hand does something else for a moment" do
        broken = right.map { |start, stop, pitch| start == 240 ? [start, stop, pitch + 1] : [start, stop, pitch] }
        expect(described_class.in(broken.sort).map(&:size)).to(eq([32]))
      end

      it "is none if the hand plays one note at a time, or a tune in chords" do
        single = right.each_slice(2).map(&:first)
        scale = (0...16).flat_map { |at| [[at * 24, at * 24 + 24, 60 + at], [at * 24, at * 24 + 24, 64 + at]] }
        expect(described_class.in(single)).to(be_empty)
        expect(described_class.in(scale)).to(be_empty)
      end

      it "knows a line from chords, a broken chord and a bass" do
        expect(described_class.line?(left)).to(be(true))
        expect(
          described_class.line?(
            left.flat_map { |start, stop, pitch| [[start, stop, pitch], [start, stop, pitch + 4]] }
          )
        )
          .to(be(false))
        [[45, 52, 57, 60, 64], [45, 47, 45, 47]].each do |pitches|
          expect(described_class.line?(pitches.each_with_index.map { |pitch, at| [at * 48, at * 48 + 48, pitch] }))
            .to(be(false))
        end
      end
    end
  end
end
