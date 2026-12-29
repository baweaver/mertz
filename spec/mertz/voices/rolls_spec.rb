# typed: false
# frozen_string_literal: true

module Mertz
  module Voices
    RSpec.describe Rolls do
      def rolled(*notes) = described_class.new(blank_song.with(tracks: [notes])).call.tracks.first

      it "puts the two halves of a chord together, and lets them ring" do
        expect(rolled([0, 9, 46], [0, 9, 54], [9, 28, 70], [192, 240, 48])).to(
          eq([[0, 192, 46], [0, 192, 54], [0, 192, 70], [192, 240, 48]])
        )
      end

      it "leaves a sixteenth where it is that comes before a chord" do
        # Grieg's Arietta, Op. 12 No. 1, from measure 11 to 12.
        arietta = [[0, 12, 72], [12, 108, 46], [12, 84, 54], [12, 84, 57], [12, 108, 63]]
        expect(rolled(*arietta)).to(eq(arietta))
      end

      it "leaves a short note alone that steps to the next, and notes that go on" do
        sigh = [[0, 9, 69], [9, 140, 68]]
        run = (0...8).map { |at| [at * 12, at * 12 + 12, 60 + at * 4] }
        expect([rolled(*sigh), rolled(*run)]).to(eq([sigh, run]))
      end
    end
  end
end
