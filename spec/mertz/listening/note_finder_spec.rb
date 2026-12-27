# typed: false
# frozen_string_literal: true

module Mertz
  module Listening
    RSpec.describe NoteFinder do
      def pitches(*notes) = NoteFinder.find(Listening.frames_of(notes)).map(&:pitch)

      it "finds when a note starts and stops" do
        note = NoteFinder.find(Listening.frames_of([[60, 1.0, 2.0]])).first
        expect([note.start, note.stop]).to match([be_within(0.02).of(1.0), be_within(0.02).of(2.0)])
      end

      it "hears a string struck again while it rings" do
        expect(pitches([60, 1.0, 2.0], [60, 2.0, 3.0])).to eq([60, 60])
      end

      it "doesn't take a wavering string for a new note" do
        expect(pitches([60, 1.0, 2.0], [60, 2.0, 3.0, 0.6])).to eq([60])
      end

      it "drops an overtone and keeps an octave that is played" do
        expect(pitches([48, 1.0, 2.0], [60, 1.0, 2.0, 0.7, 0.4])).to eq([48])
        expect(pitches([48, 1.0, 2.0], [60, 1.0, 2.0])).to eq([48, 60])
      end

      it "drops clicks and faint sounds" do
        expect(pitches([60, 1.0, 1.03], [62, 2.0, 3.0, 0.9, 0.32])).to be_empty
      end
    end
  end
end
