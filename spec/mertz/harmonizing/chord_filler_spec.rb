# typed: false
# frozen_string_literal: true

module Mertz
  module Harmonizing
    RSpec.describe ChordFiller do
      let(:skeleton) { score(["G4:4", "C3:4"], ["F4:4", "G2:4"], ["E4:4", "C3:4"]) }
      let(:filler) {
        ChordFiller.new(skeleton, harmonies: ChordFiller.harmonies_from(%w[C G7 C], score: skeleton))
      }

      it "restores a missing third" do
        expect(filler.fillings.flat_map(&:missing)).not_to include(:third)
      end

      it "writes a file that reads back and can be played" do
        in_folder do |folder|
          path = File.join(folder, "filled.musicxml")
          filler.write(path, rhythm: :broken)
          filled = Scores::Score.new(path)
          expect(filled.notes.size).to eq(skeleton.notes.size + filler.notes(rhythm: :broken).size)
          expect(filled.bars.map(&:length)).to eq(skeleton.bars.map(&:length))
          filled.onsets.each { |time| expect(board).to be_playable(filled.at(time).map(&:midi)) }
        end
      end

      it "keeps the written octave of a plain treble clef" do
        music = score(
          ["G5:4", "C4:4"],
          clef: true,
          guitar: true
        )
        expect(music.notes.map(&:midi).sort).to eq(midis("C3 G4"))
        filler = ChordFiller.new(music, harmonies: ChordFiller.harmonies_from(["C"], score: music))
        in_folder do |folder|
          path = File.join(folder, "filled.musicxml")
          filler.write(path)
          added = Scores::Score.new(path, guitar: true).notes.map(&:midi).sort - midis("C3 G4")
          expect(added).to eq(filler.notes.map { |note| note.pitch.midi }.sort)
        end
      end
    end
  end
end
