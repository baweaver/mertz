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

      it "says who plays, by the name of a track and the sound of its channel, and forgets neither in a copy" do
        named = [0xff, 0x03, 5, *"Voice".bytes]
        song = described_class.read(file(named, [0xc0, 53]))
        copies = [song, song.with_pickup(1), song.at_tempo(90.0), song.in_key(2), song.excerpt(from: 0, to: 48)]
        players = copies.flat_map { |copy| copy.players.map { |player| [player.name, player.sound] } }
        expect(players.uniq).to(eq([["Voice", 53]]))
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

      # In 5/8 a measure may begin in the middle of a quarter note.
      it "is written with its pickup, key and dynamics" do
        notes = [[0, 48, 60], [48, 192, 62], [192, 336, 64]]
        like = song.with(meters: [[0, 3, 4]], keys: [[0.0, -3]], dynamics: [[[0, "p"], [192, "ff"]]])
        read = Midi.read(Midi.write(notes, like: like.with(tracks: [notes]).with_pickup(1)))
        expect(read.meters).to eq([[0, 1, 4], [48, 3, 4]])
        expect(read.keys).to eq([[0.0, -3]])
        expect(Midi.read(Midi.write(notes, like: like.with(tracks: [notes]))).dynamics).to eq(like.dynamics)
      end

      it "takes the tune over its accompaniment for no dynamic in a file of its own" do
        # The tune rests in every other measure.
        notes = Array.new(8) { |bar| [[bar * BAR, bar * BAR + BAR, 45], [bar * BAR, bar * BAR + BAR, 72]] }
        notes = notes.each_with_index.flat_map { |both, bar| both.first(1 + bar % 2) }
        like = blank_song.with(tracks: [notes], dynamics: [[[0, "p"]]])
        file = Midi.write(notes, like:) { |_, pitch| pitch == 72 ? 80 : 40 }
        expect(Midi.read(file).dynamics).to eq([[[0, "p"]]])
      end

      it "says over the notes what the words say" do
        file = Midi.write([[0, 192, 60]], like: blank_song.with(words: [[96, "BELLS: let them ring"]]))
        sequence = MIDI::Sequence.new.tap { |empty| empty.read(StringIO.new(file)) }
        markers = sequence.tracks.flat_map(&:events).grep(MIDI::MetaEvent)
        markers = markers.select { |event| event.meta_type == MIDI::META_MARKER }
        expect(markers.map { |event| [event.time_from_start, event.data_as_str] }).to(
          eq([[96, "BELLS: let them ring"]])
        )
      end

      it "lets go of a note that is struck again" do
        read = Midi.read(Midi.write([[0, 192, 60], [48, 96, 60]], like: blank_song))
        expect(read.notes).to eq([[0.0, 48.0, 60], [48.0, 96.0, 60]])
      end

      it "knows where the beats are after a pickup, and in an excerpt" do
        late = song.with_pickup(0.5)
        expect(late.measures.first(2).map { |measure| [measure.number, measure.start] }).to eq([[0, 0], [1, 24]])
        expect([late.first_beat, late.excerpt(from: 0, to: 216).pickup]).to eq([24, 24])
        after = late.excerpt(from: 24, to: 216)
        expect([after.first_beat, after.pickup]).to eq([0, 0])
        expect(song.excerpt(from: 120, to: 240).first_beat).to eq(24)
      end

      it "keeps its pickup in another key, at another tempo or with other notes" do
        late = song.with_pickup(0.5)
        expect([late.in_key(2), late.at_tempo(50.0), late.with_tracks([])].map(&:pickup)).to eq([24] * 3)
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
