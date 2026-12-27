# typed: false
# frozen_string_literal: true

module Mertz
  module Songs
    RSpec.describe Dynamics do
      # A note on every beat, as hard as each number says, for so many measures.
      def changes(*measures, scale: Dynamics::USUAL)
        struck = measures.each_with_index.flat_map { |velocity, measure|
          Array.new(4) { |beat| [measure * BAR + beat * BEAT, velocity] }
        }
        Dynamics.changes(struck, scale:)
      end

      it "names how hard a line is struck, where it changes" do
        expect(changes(112, 112, 33, 80)).to eq([[0, "ff"], [2 * BAR, "pp"], [3 * BAR, "mf"]])
      end

      it "finds none in a line that never changes" do
        expect(changes(90, 90, 90)).to be_empty
      end

      it "takes a short burst for an accent" do
        soft = Array.new(8) { |beat| [beat * BEAT, 33] }
        soft[3] = [3 * BEAT, 127]
        expect(Dynamics.changes(soft, scale: Dynamics::USUAL)).to eq([[0, "pp"]])
      end

      it "copes with the thousands of accents that an orchestra may have" do
        struck = Array.new(20_000) { |beat| [beat * BEAT, beat.even? ? 33 : 112] }
        expect(Dynamics.changes(struck, scale: Dynamics::USUAL).size).to(eq(1))
      end

      it "ignores the notes that LilyPond leaves unmarked" do
        expect(changes(90, 101, 53, scale: Dynamics::LILYPOND)).to(
          eq(
            [[BAR, "ff"], [2 * BAR, "ppp"]]
          )
        )
      end
    end

    RSpec.describe "dynamics in a score" do
      # A line that is struck hard for two measures and softly for two.
      def loud_then_soft
        notes = Array.new(16) { |beat| [beat * BEAT, (beat + 1) * BEAT, 57 + beat % 3] }
        sequence = MIDI::Sequence.new
        sequence.read(StringIO.new(midi_of(notes)))
        sequence.tracks.flat_map(&:events).grep(MIDI::NoteOn).each do |event|
          event.velocity = event.time_from_start < 8 * sequence.ppqn ? 112 : 16
        end

        file = StringIO.new("".b)
        sequence.write(file)
        Midi.read(file.string)
      end

      it "are printed in the tab" do
        song = loud_then_soft
        expect(song.dynamics_of).to eq([[0, "ff"], [2 * BAR, "ppp"]])
        expect(Arranging::Converter.call(song, title: "x").musicxml).to include("<ff/>", "<ppp/>")
      end

      it "are read from MusicXML" do
        in_folder do |folder|
          path = File.join(folder, "loud.musicxml")
          File.write(path, Arranging::Converter.call(loud_then_soft, title: "x").musicxml)
          expect(Source.open(path).song.dynamics_of).to eq([[0, "ff"], [2 * BAR, "ppp"]])
        end
      end
    end
  end
end
