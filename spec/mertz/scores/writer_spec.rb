# typed: false
# frozen_string_literal: true

module Mertz
  module Scores
    RSpec.describe Writer do
      # The added notes of a chord in each part of the second measure, as [onset, duration].
      def added(count)
        before = score("E5:4", "D5:4")
        length = Rational(4, count)
        notes = Array.new(count) { |at|
          AddedNote.new(pitch: Theory::Pitch.parse("A3"), bar: before.bars.last, offset: at * length, duration: length)
        }
        in_folder do |folder|
          path = File.join(folder, "added.musicxml")
          described_class.new(before).write(path, notes:)
          found = Score.new(path).notes.select { |note| note.pitch.to_s == "A3" }
          [found.map { |note| [note.onset - 4, note.duration] }, File.read(path)]
        end
      end

      it "writes three chords to a measure of 4/4 as triplets" do
        notes, text = added(3)
        expect(notes).to(eq([[0r, 4 / 3r], [4 / 3r, 4 / 3r], [8 / 3r, 4 / 3r]]))
        expect(text.scan("<type>half</type>").size).to(eq(3))
        expect(text.scan("<actual-notes>3</actual-notes>").size).to(eq(3))
      end

      it "refuses a length that has no symbol" do
        expect { added(5) }.to(raise_error(Error, %r{4/5 quarter notes}))
      end

      it "adds a note in parentheses and leaves the others alone" do
        before = score("E5:4", "D5:4")
        added = AddedNote.new(pitch: Theory::Pitch.parse("A3"), bar: before.bars.last, offset: 1r, duration: 1 / 2r)
        in_folder do |folder|
          path = File.join(folder, "added.musicxml")
          described_class.new(before).write(path, notes: [added])
          expect(File.read(path)).to(include("parentheses"))
          after = Score.new(path)
          expect(after.notes.map { |note| [note.pitch.to_s, note.onset, note.duration] })
            .to(contain_exactly(["E5", 0r, 4r], ["D5", 4r, 4r], ["A3", 5r, 1 / 2r]))
        end
      end
    end
  end
end
