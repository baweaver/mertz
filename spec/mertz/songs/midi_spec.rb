# typed: false
# frozen_string_literal: true

module Mertz
  module Songs
    RSpec.describe Midi do
      # A file with one note, after these events. in_quarter is what its header says about time.
      def file(*events, in_quarter: 480, wait: 0)
        note = [[wait].pack("w"), [0x90, 60, 80].pack("C*"), [480].pack("w"), [0x80, 60, 0].pack("C*")].join
        track = [*events.map { |event| "\0".b + event.pack("C*") }, note, "\0\xff\x2f\0".b].join
        "MThd#{[6, 0, 1, in_quarter].pack("Nnnn")}MTrk#{[track.bytesize].pack("N")}".b + track
      end

      it "reads a whole file" do
        expect(described_class.read(file).notes).to(eq([[0, 48, 60]]))
      end

      {
        "is cut short" => -> { file[0, 30] },
        "counts time in frames" => -> { file(in_quarter: 0xe728) },
        "has no ticks" => -> { file(in_quarter: 0) },
        "has a meter without beats" => -> { file([0xff, 0x58, 4, 0, 2, 24, 8]) },
        "has a meter of no length" => -> { file([0xff, 0x58, 4, 4, 200, 24, 8]) },
        "goes on for days" => -> { file(in_quarter: 1, wait: 200_000_000) }
      }.each do |name, data|
        it "refuses a file that #{name}" do
          expect { described_class.read(instance_exec(&data)) }.to(raise_error(Midi::Unreadable))
        end
      end

      it "takes no notice of a tempo of 0" do
        song = described_class.read(file([0xff, 0x51, 3, 0, 0, 0]))
        expect(song.tempos).to(eq([[0.0, Midi::DEFAULT_TEMPO]]))
      end
    end

    RSpec.describe Midi::Song do
      # B repeats over a bass that comes home to E, with one sharp.
      def song(*basses, sharps: 1)
        pedal = Array.new(basses.size * 8) { |at| [at * 24, at * 24 + 24, 71] }
        low = basses.each_with_index.map { |pitch, bar| [bar * 192, bar * 192 + 192, pitch] }
        described_class.new(tracks: [pedal, low], tempos: [[0.0, 90.0]], meters: [[0, 4, 4]], keys: [[0.0, sharps]])
      end

      it "is at home where the bass ends, if the key signature agrees" do
        expect(song(40, 45, 47, 40).home).to(eq(4))
        expect(song(43, 45, 38, 43).home).to(eq(7))
      end

      # The last chord is G, B and E. With a D it would be G major.
      it "knows a minor chord with its third in the bass" do
        last = song(40, 45, 47, 43)
        chord = [[3 * 192, 4 * 192, 64]]
        ending = -> (notes) {
          described_class
            .new(tracks: [*last.tracks, notes], tempos: last.tempos, meters: last.meters, keys: last.keys)
            .home
        }
        expect(ending.call(chord)).to(eq(4))
        expect(ending.call([*chord, [3 * 192, 4 * 192, 62]])).to(eq(7))
      end

      it "goes by the longest notes if it ends somewhere else" do
        expect(song(40, 40, 40, 47).home).to(eq(song(40, 40, 40, 45).home))
      end
    end

    RSpec.describe Midi::Song do
      let(:song) do
        notes = Array.new(4) { |bar| [bar * BAR, (bar + 1) * BAR + 24, 60 + bar] }
        blank_song.with(
          tracks: [notes],
          tempos: [[0.0, 60.0], [BAR.to_f, 90.0], [3.0 * BAR, 120.0]],
          dynamics: [[[0, "p"], [2 * BAR + 48, "f"]]],
          words: [[0, "Lento"], [2 * BAR, "dolce"]]
        )
      end

      it "cuts measures out, with what still holds when they start" do
        part = Source.new(title: "x", song:).excerpt(3..3).song
        expect(part.notes).to eq([[0, BAR, 62]])
        expect(part.tempos).to eq([[0.0, 90.0]])
        expect(part.dynamics).to eq([[[0, "p"], [48, "f"]]])
        expect(part.words).to eq([[0, "dolce"]])
      end

      it "says when there are no such measures" do
        source = Source.new(title: "x", song:)
        expect { source.excerpt(9..12) }.to raise_error(Error, /no measures 9-12/)
      end

      it "knows the note it is at home on" do
        scale = [57, 59, 60, 62, 64, 65, 68, 69].each_with_index.map { |pitch, index|
          [index * BEAT, (index + 1) * BEAT, pitch]
        }
        expect(blank_song.with(tracks: [scale], keys: [[0.0, 0]]).home).to eq(9)
      end
    end

    RSpec.describe Midi do
      it "survives a round trip" do
        notes = [[0, 48, 40], [0, 96, 64], [48, 96, 47]]
        expect(Midi.quantise(Midi.read(midi_of(notes)).notes).first).to eq(notes)
      end

      it "refuses other files" do
        expect { Midi.read("not midi") }.to raise_error(Error, /not a MIDI file/)
      end
    end
  end
end
