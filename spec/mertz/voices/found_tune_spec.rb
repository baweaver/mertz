# typed: false
# frozen_string_literal: true

module Mertz
  module Voices
    RSpec.describe FoundTune do
      let(:tune) {
        [76, 77, 79, 81, 79, 77, 76, 74].each_with_index.map { |pitch, at| [at * 48, at * 48 + 48, pitch] }
      }
      let(:chords) { Array.new(8) { |at| [48, 55, 64].map { |pitch| [at * 48, at * 48 + 48, pitch] } }.flatten(1) }

      def split(*tracks)
        described_class
          .split(
            Songs::Midi::Song.new(tracks:, tempos: [[0.0, 90.0]], meters: [[0, 4, 4]], keys: [[0.0, 0]])
          )
          .tracks
      end

      it "puts the tune in a part of its own, whatever part it was in" do
        expect(split([*chords, *tune].sort)).to(eq([tune, chords.sort]))
        expect(split(chords, tune)).to(eq([tune, chords.sort]))
      end

      it "finds the same tune after a pickup of an eighth" do
        song = Songs::Midi.read(File.binread(File.expand_path("../../../corpus/chopin-prelude-op28-no4.mid", __dir__)))
        song = song.with(meters: song.meters.first(1))
        tracks = song.tracks.map { |track| track.map { |start, stop, pitch| [start + 24, stop + 24, pitch] } }
        late = described_class.split(song.with(tracks:).with_pickup(0.5)).tracks.first
        tune = described_class.split(song).tracks.first
        expect(late.map { |start, _, pitch| [start - 24, pitch] }).to(
          eq(tune.map { |start, _, pitch| [start, pitch] })
        )
      end
    end
  end
end
