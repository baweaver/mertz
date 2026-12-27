# typed: false
# frozen_string_literal: true

module Mertz
  module Listening
    # The whole way from sound to notes. It needs the model, which isn't part of Mertz.
    RSpec.describe Recognizer do
      it "hears what the synthesizer plays" do
        skip "the basic-pitch model isn't here" unless File.file?(Recognizer::MODEL)
        skip "ffmpeg isn't installed" unless Common::Programs.find("ffmpeg")
        played = [[0, 48, 45], [48, 96, 52], [96, 144, 57], [144, 192, 60], [192, 288, 64]]
        in_folder do |folder|
          path = File.join(folder, "chord.wav")
          Tabs::Export.write(tab_of(played), path:)
          heard = Transcription.of(path)
          expect(heard.notes.map(&:pitch)).to eq(played.map(&:last))
          expect(heard.bpm).to be_within(3).of(60).or be_within(6).of(120)
        end
      end

      it "says where to get the model" do
        expect {
          Recognizer.new(model: "/nowhere.onnx")
        }
          .to raise_error(Error, /basic-pitch/)
      end
    end
  end
end
