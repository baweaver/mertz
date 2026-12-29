# typed: false
# frozen_string_literal: true

module Mertz
  module Songs
    RSpec.describe "a score with a measure split at a repeat" do
      # Three beats, two, one, and three again, all in 3/4.
      let(:score) do
        note = "<note><pitch><step>C</step><octave>4</octave></pitch><duration>1</duration>" \
          "<voice>1</voice><type>quarter</type></note>"
        opening = "<attributes><divisions>1</divisions><time><beats>3</beats>" \
          "<beat-type>4</beat-type></time></attributes>"
        measures = [3, 2, 1, 3].each_with_index.map { |beats, index|
          "<measure number='#{index + 1}'>#{opening if index.zero?}#{note * beats}</measure>"
        }
        "<score-partwise version='3.1'><part-list><score-part id='P1'><part-name>x</part-name>" \
          "</score-part></part-list><part id='P1'>#{measures.join}</part></score-partwise>"
      end

      it "keeps every barline" do
        in_folder do |folder|
          path = File.join(folder, "split.musicxml")
          File.write(path, score)
          source = Source.open(path)
          measures = Arranging::Converter
            .new(source.song, title: "x")
            .tab(tuning: "standard")
            .measures
          expect(measures.map { |measure| measure.start / BEAT }).to eq([0, 3, 5, 6])
        end
      end
    end

    RSpec.describe "a score with a measure that is a hair too long" do
      # Four quarter notes in each, with 160 divisions to a quarter. The first note of the second lasts for 163.
      let(:score) do
        note = -> (length) {
          "<note><pitch><step>C</step><octave>4</octave></pitch><duration>#{length}</duration><voice>1</voice></note>"
        }
        opening = "<attributes><divisions>160</divisions><time><beats>4</beats><beat-type>4</beat-type></time>" \
          "</attributes>"
        measures = [160, 163, 160].each_with_index.map { |length, index|
          "<measure number='#{index + 1}'>#{opening if index.zero?}#{note.call(length)}#{note.call(160) * 3}</measure>"
        }
        "<score-partwise version='3.1'><part-list><score-part id='P1'><part-name>x</part-name></score-part>" \
          "</part-list><part id='P1'>#{measures.join}</part></score-partwise>"
      end

      it "keeps the notes after it on the beat" do
        in_folder do |folder|
          path = File.join(folder, "long.musicxml")
          File.write(path, score)
          song = Source.open(path).song
          expect(song.measures.map(&:start)).to eq([0, BAR, 2 * BAR])
          expect(song.notes.map(&:first).last(4)).to eq([8, 9, 10, 11].map { |beat| beat * BEAT })
        end
      end
    end

    RSpec.describe "who plays in a score" do
      it "says it for each staff, by the name, the sound and the words" do
        note = "<note><pitch><step>C</step><octave>4</octave></pitch><duration>4</duration><staff>%s</staff>%s</note>"
        words = "<lyric><text>La</text></lyric>"
        parts = {"P1" => format(note, 1, words), "P2" => format(note, 1, "") + format(note, 2, "")}
        about = "<score-part id='P1'><part-name>Oboe</part-name><midi-instrument id='x'><midi-program>69</midi-program>" \
          "</midi-instrument></score-part><score-part id='P2'><part-name>Piano</part-name></score-part>"
        measures = parts.map { |id, notes|
          "<part id='#{id}'><measure number='1'><attributes><divisions>1</divisions></attributes>#{notes}</measure></part>"
        }
        song = FromScore.from(
          score_from("<score-partwise><part-list>#{about}</part-list>#{measures.join}</score-partwise>")
        )
        expect(song.players.map { |player| [player.name, player.sound, player.words] }).to(
          eq([["Oboe", 68, true], ["Piano", nil, false], ["Piano", nil, false]])
        )
      end
    end

    RSpec.describe "a score with hairpins" do
      def wedge(type, number: 1)
        "<direction><direction-type><wedge type='#{type}' number='#{number}'/></direction-type></direction>"
      end

      def hairpins(*measures)
        opening = "<attributes><divisions>1</divisions></attributes>"
        body = measures.map.with_index { |inside, index| "<measure>#{opening if index.zero?}#{inside}</measure>" }
        FromScore.from(score_from("<score-partwise><part id='P1'>#{body.join}</part></score-partwise>")).hairpins
      end

      let(:note) { "<note><pitch><step>C</step><octave>4</octave></pitch><duration>2</duration></note>" }

      it "knows where each starts and stops" do
        found = hairpins(
          note + wedge("crescendo") + note,
          note + wedge("stop") + wedge("diminuendo") + note + wedge("stop")
        )
        expect(found).to eq([[96, "crescendo"], [288, "diminuendo"], [384, "stop"]])
      end

      it "has one at a time, of two together the longer" do
        both = wedge("crescendo") + wedge("diminuendo", number: 2)
        found = hairpins(both + note + wedge("stop") + note + wedge("stop", number: 2), wedge("crescendo") + note)
        expect(found).to eq([[0, "diminuendo"], [192, "stop"]])
      end
    end

    RSpec.describe "a score with its repeats written out" do
      def open_text(text)
        in_folder do |folder|
          path = File.join(folder, "repeats.musicxml")
          File.write(path, text)
          Source.open(path)
        end
      end

      def heard(source) = source.song.notes.map { |start, _, pitch| [start / BAR, pitch - 60] }.sort

      let(:endings) { signed([], ["[1", ":|"], ["[2"], []) }

      it "plays the music again before the second ending, and says so" do
        source = open_text(endings)
        expect(heard(source)).to eq([[0, 0], [1, 1], [2, 0], [3, 2], [4, 3]])
        expect(source.repeats).to include("measures 1-2, 1, 3-4 of the score, counted here as 1-5")
      end

      it "says nothing about a score without repeats" do
        source = open_text(signed([], []))
        expect([source.repeats, source.passage(2..2).song.notes.size]).to eq([nil, 1])
      end

      it "takes an excerpt by the numbers on the page" do
        source = open_text(endings)
        expect(heard(source.passage(3..4))).to eq([[0, 2], [1, 3]])
        expect(source.passage(3..4).repeats).to eq("Plays measures 3-4 of the score, counted here as 1-2.")
        expect(source.passage(2..3).repeats).to(
          eq(
            "Plays measure 2 of the score, counted here as 1. Without 3, which never comes right after those."
          )
        )
        expect { source.passage(9..12) }.to raise_error(Error, /no measures 9-12/)
      end

      it "holds a tie into both endings" do
        ties = %w[start stop stop]
        text = signed([], ["[1", ":|"], ["[2"])
          .gsub(%r{<pitch>.*?</pitch>}, "<pitch><step>C</step><octave>4</octave></pitch>")
          .gsub("</duration>") { "</duration><tie type='#{ties.shift}'/>" }
        expect(open_text(text).song.notes.sort).to eq([[0, 2 * BAR, 60], [2 * BAR, 4 * BAR, 60]])
      end

      it "goes back to the tempo and the loudness of the place it goes back to" do
        slow, fast = [["p", 60], ["ff", 120]].map { |dynamic, tempo|
          "<direction><direction-type><dynamics><#{dynamic}/></dynamics></direction-type><sound tempo='#{tempo}'/></direction>"
        }
        text = signed([], ["|:"], [":|"], opening: slow).sub("<measure number='3'>") { |measure| measure + fast }
        song = open_text(text).song
        bars = [0, 2, 3, 4].map { |bar| bar * BAR }
        expect(song.tempos).to eq(bars.map(&:to_f).zip([60.0, 120.0, 60.0, 120.0]))
        expect(song.dynamics_of).to eq(bars.zip(%w[p ff p ff]))
      end

      it "makes one measure of a short last one and the pickup it goes back to" do
        text = signed([], [], [":|"], [])
          .sub("<duration>4", "<duration>1")
          .then { |all| all.reverse.sub("4>noitarud<", "4>noitarud<").reverse }
        third = text.index("<measure number='3'")
        text = text[...third] + text[third..].sub("<duration>4", "<duration>3")
        measures = open_text(text).song.measures
        expect(measures.map { |measure| [measure.number, measure.length / BEAT] })
          .to eq([[0, 1], [1, 4], [2, 4], [3, 4], [4, 3], [5, 4]])
      end
    end
  end
end
