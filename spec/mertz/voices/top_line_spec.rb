# typed: false
# frozen_string_literal: true

module Mertz
  module Voices
    RSpec.describe TopLine do
      let(:pitches) { [64, 65, 67, 69, 67, 65, 64, 62] }
      let(:tune) { line_of(pitches) }
      let(:chord) { [[0, 2 * BAR, 52]] }

      def line_of(pitches) = pitches.each_with_index.map { |pitch, at| [at * BEAT, at * BEAT + BEAT, pitch] }

      # What a tab with these notes has of the tune.
      def carried(notes)
        song = blank_song.with(tracks: [(tune + chord).sort, []])
        described_class.new(song, tracks: [0]).carried(tab_of(notes, octaves: false))
      end

      it "is whole where the line is, or where all of it went to another octave" do
        expect([carried(tune), carried(line_of(pitches.map { |pitch| pitch - 12 }))]).to eq([1.0, 1.0])
      end

      it "sank where it is two octaves down, though one would do" do
        sunk = [12, 30].map { |up|
          written = line_of(pitches.map { |pitch| pitch + up })
          down = written.map { |start, stop, pitch| [start, stop, pitch - 24] }
          described_class.new(blank_song.with(tracks: [written, []]), tracks: [0]).sunk(tab_of(down, octaves: false))
        }
        expect(sunk).to eq([1.0, 0.0])
      end

      it "says how many octaves lower it lies on average" do
        line = described_class.new(blank_song.with(tracks: [tune, []]), tracks: [0])
        half = tune.each_with_index.map { |(start, stop, pitch), at| [start, stop, at < 4 ? pitch : pitch - 12] }
        expect([half, tune].map { |notes| line.depth(tab_of(notes, octaves: false)) }).to eq([0.5, 0.0])
      end

      it "misses what isn't there" do
        expect(carried(tune.drop(2))).to eq(0.75)
      end

      it "goes on in the other hand where the right one only runs on above it" do
        figure = (0...24).map { |at| [at * 16, at * 16 + 16, [76, 83, 80, 88][at % 4]] }
        low = [59, 61, 59, 57].each_with_index.map { |pitch, at| [at * 96, at * 96 + 96, pitch] }
        song = blank_song.with(tracks: [figure, low])
        over = BrokenChords.in([*figure, *low].sort)
        tabs = [figure, low].map { |notes| tab_of(notes, octaves: false) }
        found = [Set.new, over].map { |above| described_class.new(song, tracks: [0], over: above) }
        expect(found.map { |line| tabs.index(tabs.max_by { |tab| line.carried(tab) }) }).to eq([0, 1])
      end

      it "counts every place where the line goes on in another octave" do
        expect(carried(line_of([64, 65, 67, 57, 67, 65, 64, 62]))).to eq(0.75)
        expect(carried(line_of([64, 65, 67, 69, 55, 53, 52, 50]))).to eq(0.875)
      end
    end
  end
end
