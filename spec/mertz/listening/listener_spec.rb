# typed: false
# frozen_string_literal: true

module Mertz
  module Listening
    RSpec.describe Listener do
      # Twenty seconds of eighths, on which the recognizer is sure of every other one.
      let(:played) { Array.new(80) { |at| [60 + at % 7, at * 0.25, at * 0.25 + 0.2] } }
      let(:sure) { played.each_slice(2).map(&:first) }
      let(:recording) { Recording.new(title: "a", samples: Array.new(20 * 100, 0.1), rate: 100) }
      let(:recognizer) { hearing(sure) }

      before do
        stub_const("Mertz::Listening::Piano::RATE", 100)
        allow(Recording).to(receive(:load).and_return(recording))
      end

      # Without the model itself, which would have to be there.
      def hearing(notes)
        Recognizer.allocate.tap { |one|
          allow(one).to(receive(:frames).and_return(Listening.frames_of(notes, length: 20.0)))
        }
      end

      # Hears what it is given, and counts the seconds of each time that it was asked.
      def piano(notes)
        asked = []
        Piano.allocate.tap do |model|
          allow(model).to(receive(:asked).and_return(asked))
          allow(model).to(receive(:call)) { |samples|
            asked << samples.size / 100
            notes.map { |pitch, start, stop|
              Piano::Note.new(pitch:, start:, stop:, velocity: 80, begins: true, ends: true)
            }
          }
        end
      end

      it "takes all notes from the model for pianos if that hears what is sure" do
        model = piano(played)
        heard = described_class.new(recognizer:, piano: model).call("a.mp3")
        expect([heard.surer, heard.notes.size]).to(eq([true, 80]))
        expect(model.asked).to(eq([8, 20]))
      end

      it "stays with the recognizer, after a few seconds, if that model misses much of it" do
        model = piano(played.select { |pitch, _, _| pitch < 64 })
        heard = described_class.new(recognizer:, piano: model).call("a.mp3")
        expect([heard.surer, heard.notes.size]).to(eq([false, 40]))
        expect(model.asked).to(eq([8]))
      end

      it "stays with the recognizer if that model loses its way later on" do
        model = piano(played.select { |_, start, _| start < 10 })
        heard = described_class.new(recognizer:, piano: model).call("a.mp3")
        expect([heard.surer, model.asked]).to(eq([false, [8, 20]]))
      end

      it "asks nobody about a handful of notes" do
        few = hearing(sure.first(5))
        model = piano(played)
        expect(described_class.new(recognizer: few, piano: model).call("a.mp3").notes.size).to(eq(5))
        expect(model.asked).to(be_empty)
      end

      it "needs no other model" do
        heard = described_class.new(recognizer:).call("a.mp3", bpm: 120.0)
        expect([heard.surer, heard.bpm]).to(eq([false, 120.0]))
      end
    end
  end
end
