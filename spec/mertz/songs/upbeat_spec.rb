# typed: false
# frozen_string_literal: true

require "json"

module Mertz
  module Songs
    RSpec.describe Upbeat do
      corpus = File.expand_path("../../../corpus", __dir__)
      pieces = JSON.parse(File.read(File.join(corpus, "sources.json")), symbolize_names: true)

      # Counted by hand on the engraved scores.
      pieces.each do |piece|
        beats = piece[:pickup]
        it "finds #{beats.zero? ? "no pickup" : "a pickup of #{beats}"} in #{piece[:title]}" do
          song = Midi.read(File.binread(File.join(corpus, piece[:file])))
          expect(described_class.in(song)).to eq(beats.zero? ? nil : beats)
        end
      end

      # In 3/4: a bass on the first beat and two chords after it.
      def waltz(from:, measures: 16, **more)
        notes = Array
          .new(measures) { |bar|
            start = from + bar * 144
            home = bar.even? ? 45 : 40
            [[start, start + 144, home], *[1, 2].map { |beat| [start + beat * 48, start + beat * 48 + 48, home + 19] }]
          }
          .flatten(1)
        Midi::Song.new(tracks: [notes], tempos: [[0.0, 90.0]], meters: [[0, 3, 4]], keys: [[0.0, 0]], **more)
      end

      def early(song) = song.with_tracks([[[0, 48, 64], *song.notes]])

      it "goes by where the basses, the long notes and the harmony are" do
        expect(described_class.in(waltz(from: 0))).to be_nil
        expect(described_class.in(early(waltz(from: 48)))).to eq(1.0)
      end

      it "says nothing where a rest at the start shows the barline, or a file has its own idea of it" do
        expect(described_class.in(waltz(from: 48))).to be_nil
        expect(described_class.in(early(waltz(from: 48)).with_pickup(0.5))).to be_nil
        changing = early(waltz(from: 48)).with(meters: [[0, 1, 4], [48, 3, 4]])
        expect(described_class.in(changing)).to be_nil
      end

      it "needs more than a few measures" do
        expect(described_class.in(early(waltz(from: 48, measures: 6)))).to be_nil
      end
    end
  end
end
