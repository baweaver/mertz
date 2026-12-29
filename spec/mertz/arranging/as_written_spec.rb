# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    RSpec.describe AsWritten do
      # Sixteenths over a bass on each beat.
      def song(line, basses, bpm: 60.0)
        sixteenth = BEAT / 4
        tune = line.each_with_index.map { |pitch, index| [index * sixteenth, (index + 1) * sixteenth, pitch] }
        low = basses.each_with_index.map { |pitch, index| [index * BEAT, (index + 1) * BEAT, pitch] }
        blank_song.with(tracks: [[*tune, *low].sort], tempos: [[0.0, bpm]])
      end

      def tabs(song)
        moved = Converter.call(song, title: "x", tuning: "standard")
        [moved, described_class.new(song, title: "x").call(moved)]
      end

      def tops(tab) = tab.steps.map { |step| step.shape.pitches.max }

      # Down from C sharp and up again in A major, in the first position but for its top.
      let(:run) { [73, 71, 69, 68, 66, 64, 62, 61, 60, 61, 62, 64, 66, 68, 69, 71] * 2 }

      it "keeps the top of a run that a hand can play" do
        music = song(run, [45, 40, 45, 40] * 2)
        moved, whole = tabs(music)
        expect(tops(moved)).not_to eq(run)
        expect(tops(whole)).to eq(run)
        expect(whole.result.octaved).to be_empty
        expect(Guitar::Haste.in(whole.steps, clock: whole.clock)).to be_empty
      end

      it "leaves a note in another octave only where no hand gets to it" do
        leaps = [41, 82, 41, 82, 41, 82, 41, 82]
        moved, whole = tabs(song(leaps, [], bpm: 120.0))
        expect(moved.result.octaved).not_to be_empty
        expect(whole.result.octaved).not_to be_empty
        expect(whole.result.octaved.size).to be <= moved.result.octaved.size
      end

      it "gives back a tab that has every note in its place" do
        moved, whole = tabs(song([60, 62, 64, 65], [48]))
        expect(whole).to be(moved)
      end
    end
  end
end
