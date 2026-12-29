# typed: false
# frozen_string_literal: true

module Mertz
  module Listening
    RSpec.describe Phrasing do
      # The recognizer's notes, given as [pitch, start, stop], with the strings still
      # sounding faintly until the time given for them.
      def phrased(*notes, fading: {})
        heard = notes.map { |pitch, start, stop|
          HeardNote.new(pitch:, start:, stop:, attack: 0.9, loudness: 0.8)
        }
        traces = fading.map { |pitch, stop| [pitch, 0.0, stop, 0.0, 0.2] }
        Phrasing.new(heard, frames: Listening.frames_of(traces)).notes
      end

      def stops(...) = phrased(...).map { |note| note.stop.round(1) }

      it "puts a rolled chord back together" do
        rolled = phrased([48, 1.0, 2.0], [55, 1.06, 2.0], [60, 1.12, 2.0])
        expect(rolled.map(&:start)).to eq([1.0, 1.0, 1.0])
      end

      it "leaves the ends of notes alone that are sure" do
        heard = [[48, 1.0, 2.0], [55, 1.06, 1.5], [60, 1.12, 1.4]].map { |pitch, start, stop|
          HeardNote.new(pitch:, start:, stop:, attack: 0.9, loudness: 0.8)
        }
        notes = Phrasing.new(heard, frames: Listening.frames_of([[60, 0.0, 3.0, 0.0, 0.2]]), sure: true).notes
        expect(notes.map { |note| [note.start, note.stop] }).to(eq([[1.0, 2.0], [1.0, 1.5], [1.0, 1.4]]))
      end

      it "leaves a fast melody alone" do
        melody = phrased([60, 1.0, 1.1], [62, 1.1, 1.2], [64, 1.2, 1.3])
        expect(melody.map(&:start)).to eq([1.0, 1.1, 1.2])
      end

      it "lets an arpeggio ring until it has faded" do
        broken = [[48, 1.0, 1.4], [55, 1.5, 1.8], [64, 2.0, 2.3]]
        expect(stops(*broken, fading: {48 => 3.0, 55 => 3.0, 64 => 3.0})).to all(eq(3.0))
      end

      it "ends a note where the line steps on, where a chord follows, or where it returns" do
        fading = {60 => 3.0}
        expect(stops([60, 1.0, 1.4], [62, 2.0, 2.5], fading:).first).to eq(2.0)
        chord = [40, 52, 67].map { |pitch| [pitch, 2.0, 2.5] }
        expect(stops([60, 1.0, 1.4], *chord, fading:).first).to eq(2.0)
        expect(stops([60, 1.0, 1.4], [60, 2.0, 2.5], fading:).first).to eq(2.0)
      end
    end
  end
end
