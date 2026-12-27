# typed: false
# frozen_string_literal: true

module Mertz
  module Listening
    RSpec.describe Transcription do
      it "keeps loose timing off the fine grids" do
        late = [0.0, 0.05, -0.04, 0.03, 0.06, 0.0]
        notes = late.each_with_index.map { |by, index|
          start = 0.5 + index * 0.5 + by
          [index.even? ? 48 : 64, start, start + 0.4]
        }
        song = Transcription
          .new(Listening.frames_of(notes), title: "loose", bpm: 60.0)
          .song
        starts = song.notes.map(&:first).sort
        expect(starts.each_cons(2).map { |one, other| other - one }).to all(be >= 12)
      end

      it "writes a waltz in measures of three" do
        notes = Array.new(12) { |index|
          [index % 3 == 0 ? 48 : 64, 0.5 + index * 0.6, 1.0 + index * 0.6]
        }
        song = Transcription
          .new(Listening.frames_of(notes, length: 9.0), title: "waltz", bpm: 100.0)
          .song(beats: 3, beat_type: 4)
        starts = Songs::Midi.quantise(song.notes).first.map(&:first)
        expect(starts).to eq((0..11).map { |beat| beat * 48 })
        expect(song.meters).to eq([[0, 3, 4]])
      end

      it "says when there is nothing to hear" do
        expect { Transcription.new(Listening.frames_of([]), title: "silence") }
          .to raise_error(Error, /no notes heard/)
      end
    end
  end
end
