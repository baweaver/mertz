# typed: false
# frozen_string_literal: true

module Mertz
  module Scores
    RSpec.describe Writer do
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
