# typed: false
# frozen_string_literal: true

module Mertz
  RSpec.describe Score do
    it "reads the same music from a compressed file" do
      container = MusicXml.document
      files = container.add_element("container").add_element("rootfiles")
      files.add_element("rootfile", "full-path" => "minuet.musicxml")
      in_folder do |folder|
        path = File.join(folder, "minuet.mxl")
        Zip::File.open(path, create: true) do |archive|
          archive.get_output_stream("META-INF/container.xml") { |file| file.write(container.to_s) }
          archive.add("minuet.musicxml", fixture("minuet.musicxml"))
        end

        packed, plain = [path, fixture("minuet.musicxml")].map do |file|
          Score.new(file).notes.map { |note| [note.onset, note.midi] }
        end

        expect(packed).to eq(plain)
      end
    end

    it "says when a compressed file is damaged" do
      in_folder do |folder|
        path = File.join(folder, "broken.mxl")
        File.binwrite(path, "PK\x03\x04 and nothing else")
        expect { Score.new(path) }.to raise_error(Error, /damaged/)
      end
    end

    it "refuses files that declare XML entities" do
      in_folder do |folder|
        path = File.join(folder, "evil.musicxml")
        File.write(path, "<!DOCTYPE x [<!ENTITY a \"b\">]><score-partwise/>")
        expect { Score.new(path) }.to raise_error(Error, /entities/)
      end
    end
  end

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
        filled = Score.new(path)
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
        added = Score.new(path, guitar: true).notes.map(&:midi).sort - midis("C3 G4")
        expect(added).to eq(filler.notes.map { |note| note.pitch.midi }.sort)
      end
    end
  end

  RSpec.describe BassWriter do
    it "leaves a line alone when it states its own bass" do
      cello = score(
        [
          ("G2 D3 B3 A3 B3 D3 B3 D3 " * 2)
            .split
            .map { |name| "#{name}:1/4" }
            .join(" ")
        ],
        fifths: 1
      )
      expect(BassWriter.new(cello).notes.map(&:reason)).to eq(["the line states its own bass"])
    end

    it "puts the roots under a high line" do
      tune = score(["E4:1 G4:1 C5:1 G4:1"], ["D4:1 G4:1 B4:1 G4:1"], ["C4:1 E4:1 G4:1 C5:1"])
      found = BassWriter.new(tune).notes.map { |note| note.pitch.to_s[0] }
      expect([found.first, found.last]).to eq(%w[C C])
    end
  end
end
