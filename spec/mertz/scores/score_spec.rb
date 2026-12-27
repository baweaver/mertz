# typed: false
# frozen_string_literal: true

require "tmpdir"

module Mertz
  module Scores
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

    RSpec.describe Score do
      # A score of one measure, or of what stands in for a part of it.
      def damaged(from, to)
        written = <<~XML
          <score-partwise><part id="P1"><measure number="1">
          <attributes><divisions>2</divisions><time><beats>4</beats><beat-type>4</beat-type></time></attributes>
          <sound tempo="90"/>
          <note><pitch><step>C</step><octave>4</octave></pitch><duration>2</duration></note>
          <backup><duration>2</duration></backup>
          <note><pitch><step>E</step><octave>4</octave></pitch><duration>8</duration></note>
          </measure></part></score-partwise>
        XML
        raise "nothing to replace" unless written.include?(from)

        in_folder do |folder|
          path = File.join(folder, "damaged.musicxml")
          File.write(path, written.sub(from, to))
          described_class.new(path)
        end
      end

      {
        "a quarter note divided into nothing" => ["<divisions>2", "<divisions>0", /divides/],
        "a meter without beats" => ["<beats>4", "<beats>0", %r{no meter, 0/4}],
        "a meter without a beat type" => ["<beat-type>4</beat-type>", "", /no meter/],
        "a step that is none" => ["<step>C", "<step>H", /no note, H4/],
        "a note without an octave" => ["<octave>4</octave>", "", /no note, C/],
        "a note that never ends" => ["<duration>8", "<duration>200000000", /lasts for/]
      }.each do |name, (from, to, message)|
        it "explains #{name}" do
          expect { damaged(from, to) }.to(raise_error(Error, message))
        end
      end

      it "takes no notice of a tempo that is none" do
        expect(damaged("tempo=\"90\"", "tempo=\"72\"").tempos).to(eq([[0, 72.0]]))
        ["0", ""].each { |tempo| expect(damaged("tempo=\"90\"", "tempo=\"#{tempo}\"").tempos).to(be_empty) }
      end

      it "goes back no further than to the start of a measure" do
        onsets = damaged("<backup><duration>2", "<backup><duration>40").notes.map(&:onset)
        expect(onsets).to(eq([0, 0]))
      end

      {
        "is empty" => ["", /doesn't say/],
        "declares entities" => ["<!DOCTYPE c [<!ENTITY a \"b\">]><container/>", /entities/]
      }.each do |name, (container, message)|
        it "explains a compressed file whose list of files #{name}" do
          in_folder do |folder|
            path = File.join(folder, "a.mxl")
            Zip::File.open(path, create: true) do |archive|
              archive.get_output_stream("META-INF/container.xml") { |file| file.write(container) }
            end

            expect { described_class.new(path) }.to(raise_error(Error, message))
          end
        end
      end
    end

    RSpec.describe Score do
      def note(step, text: nil)
        lyric = text &&
          "<lyric number=\"1\"><text>#{text}</text></lyric><lyric number=\"2\"><text>other,</text></lyric>"
        "<note><pitch><step>#{step}</step><octave>5</octave></pitch><duration>1</duration>#{lyric}</note>"
      end

      def part(id, notes) = "<part id=\"#{id}\"><measure number=\"1\"><attributes><divisions>1</divisions><time><beats>4</beats><beat-type>4</beat-type></time></attributes>#{notes.join}</measure></part>"

      let(:score) do
        piano = Array.new(4) { note("C") }
        voice = [note("E", text: "Good"), note("F", text: "night,"), note("G"), note("A", text: "all")]
        Dir.mktmpdir do |folder|
          path = File.join(folder, "song.musicxml")
          File.write(path, "<score-partwise>#{part("P1", piano)}#{part("P2", voice)}</score-partwise>")
          described_class.new(path)
        end
      end

      it "reads the first verse, and who sings it" do
        expect(score.verse).to(eq([[0, "Good"], [1, "night,"], [3, "all"]]))
        expect(score.sung.map { |note| note.pitch.midi % 12 }).to(eq([4, 5, 7, 9]))
      end

      it "pauses where the syllable after a comma is sung" do
        expect(score.pauses).to(eq([3]))
      end
    end
  end
end
