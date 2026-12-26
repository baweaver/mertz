# typed: false
# frozen_string_literal: true

require "tmpdir"

module Mertz
  RSpec.describe Score do
    def note(step, text: nil)
      lyric = text && "<lyric number=\"1\"><text>#{text}</text></lyric><lyric number=\"2\"><text>other,</text></lyric>"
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
