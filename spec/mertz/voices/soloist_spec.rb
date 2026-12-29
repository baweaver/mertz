# typed: false
# frozen_string_literal: true

module Mertz
  module Voices
    RSpec.describe Soloist do
      # Notes of a beat each, or two at a time.
      def line(pitch, beats: 16) = Array.new(beats) { |at| [at * BEAT, at * BEAT + BEAT, pitch + at % 3] }
      def chords(pitch) = line(pitch) + line(pitch + 4)

      # A song from pairs of what a part is called and its notes.
      def song(*parts) = blank_song.with(
        tracks: parts.map(&:last),
        players: parts.map { |player, _|
          player.is_a?(Hash) ? Songs::Player.new(**player) : Songs::Player.new(name: player)
        }
      )

      def track(*parts) = described_class.in(song(*parts))&.track

      let(:piano) { [["Piano", chords(60)], ["Piano", line(40)]] }

      it "finds a singer over a piano or a guitar, wherever the part is" do
        expect(track(["Voice", line(67)], *piano)).to eq(0)
        expect(track(["", []], *piano, ["Soprano", line(67)])).to eq(3)
        expect(track(["Voice", line(67)], ["Guitar", chords(50)])).to eq(0)
      end

      it "finds an instrument over a piano, but not over a guitar, which is a duet" do
        expect(track(["Violin", line(67)], *piano)).to eq(0)
        expect(track(["Contrabass", line(40)], *piano)).to eq(0)
        expect(track(["Flute", line(67)], ["Guitar", chords(50)])).to be_nil
      end

      it "finds none in music for a piano, a guitar or an organ, though a hand or a voice has one note at a time" do
        expect(track(["Piano", line(67)], *piano)).to be_nil
        expect(track(["guitare 1", line(67)], ["guitare 2", line(60)], ["guitare 3", line(40)])).to be_nil
        expect(track(["Organ", line(67)], ["Organ", line(60)], ["Pedal", line(40)])).to be_nil
      end

      it "finds none where nothing says who plays" do
        expect(track(["", line(67)], ["", chords(60)], ["", line(40)])).to be_nil
        expect(described_class.in(blank_song.with(tracks: [line(67), chords(60), line(40)]))).to be_nil
      end

      it "finds none among several singers or instruments" do
        expect(track(["Soprano", line(67)], ["Alto", line(62)], ["Tenor", line(57)], ["Bass", line(45)])).to be_nil
        expect(track(["Soprano", line(67)], ["Tenor", line(57)], *piano)).to be_nil
        expect(track(["Violin", line(67)], ["Cello", line(45)], *piano)).to be_nil
        expect(track(["Violin", line(67)], ["Cello", line(45)])).to be_nil
      end

      it "takes a singer with a viola beside the piano, even if somebody left words in the viola's part" do
        viola = {name: "Viola", words: true}
        expect(track(["Voice", line(67)], [viola, line(60)], *piano)).to eq(0)
      end

      it "takes who has the words for the singer, unless that is the piano" do
        expect(track([{name: "Clarinet", words: true}, line(67)], ["Guitar", chords(50)])).to eq(0)
        expect(track([{name: "Piano", words: true}, line(67)], *piano)).to be_nil
      end

      it "leaves out a part that is hardly there, such as a verse that was cut" do
        expect(track(["Voice", line(67)], ["Voice", line(67, beats: 1)], *piano)).to eq(0)
        expect(track(["Flute", line(67, beats: 3)], *piano)).to be_nil
      end

      it "takes no choir on one staff for a singer, but one with notes to choose from" do
        choice = line(67) + line(60, beats: 2)
        again = line(67) + line(67).map { |start, _, pitch| [start, start + 12, pitch] }
        expect(track(["Soprano", chords(67)], *piano)).to be_nil
        expect([track(["Voice", choice], *piano), track(["Voice", again], *piano)]).to eq([0, 0])
      end

      it "puts the solo part in front, with its dynamics" do
        parts = song(*piano, [" Voice\nChant\0", line(67)]).with(dynamics: [[[0, "p"]], [[0, "p"]], [[0, "f"]]])
        soloist = described_class.in(parts)
        ordered = soloist.leading(parts)
        expect(ordered.tracks).to eq(parts.tracks.rotate(-1))
        expect(ordered.dynamics.map(&:first).map(&:last)).to eq(%w[f p p])
        expect(soloist.name).to eq("Voice Chant")
      end

      it "calls a part without a name the solo part" do
        expect(described_class.in(song([{sound: 40}, line(67)], *piano)).name).to eq("the solo part")
      end
    end
  end
end
