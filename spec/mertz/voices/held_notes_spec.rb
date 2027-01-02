# typed: false
# frozen_string_literal: true

module Mertz
  module Voices
    RSpec.describe HeldNotes do
      # The places that stay of a tune that takes the highest note at each moment, or the lowest.
      def kept(notes, by: :max_by)
        notes = notes.sort
        places = notes.each_index.group_by { |place| notes[place].first }.values.map { |struck|
          struck.public_send(by) { |place| notes[place].last }
        }
        described_class.new(notes).without_chords(places).map { |place| notes[place] }
      end

      def chord(start, length, *pitches) = pitches.map { |pitch| [start, start + length, pitch] }

      it "leaves out a chord under a note that is held, as in Grieg's Remembrances" do
        held = [0, 240, 77]
        chords = [48, 96].flat_map { |start| chord(start, 48, 69, 63, 57, 53) }
        expect(kept([held, *chords])).to(eq([held]))
      end

      it "leaves out a full chord above one, as in Solveig's Song" do
        held = [0, 132, 59]
        above = chord(84, 136, 76, 71, 67, 64)
        after = [228, 252, 59]
        notes = [held, *above, after].sort
        places = [held, above.first, after].map { |note| notes.index(note) }
        expect(described_class.new(notes).without_chords(places).map { |place| notes[place] }).to(eq([held, after]))
      end

      it "keeps a tune in chords that goes on over the end of a lower voice" do
        lower = [0, 72, 57]
        tune = [48, 96, 67]
        expect(kept([lower, *chord(48, 48, 67, 65, 55, 50)])).to(eq([lower, tune]))
        expect(kept([lower, *chord(48, 48, 67, 64, 60)])).to(eq([lower, tune]))
      end

      it "keeps a tune in chords that goes on under a note that is held for long" do
        held = [0, 264, 70]
        chords = [68, 67, 65, 65, 67].each_with_index.flat_map { |top, at|
          chord(24 + at * 24, 24, top, top - 4, top - 12)
        }
        expect(kept([held, *chords]).map(&:last)).to(eq([70, 68, 67, 65, 65, 67]))
      end

      it "keeps all of a tune in chords whose last one comes as the held note ends, as over Rachmaninoff's third bell" do
        bell = [96, 384, 49]
        answer = [[312, 73], [336, 76], [360, 75]].flat_map { |start, top| chord(start, 24, top, top - 5, top - 9) }
        expect(kept([bell, *answer]).map(&:last)).to(eq([49, 73, 76, 75]))
      end

      it "keeps one or two notes under it, and a chord that sounds on after it" do
        held = [0, 96, 77]
        expect(kept([held, *chord(48, 48, 69, 63)]).size).to(eq(2))
        expect(kept([held, *chord(48, 144, 69, 63, 57)]).size).to(eq(2))
      end
    end
  end
end
