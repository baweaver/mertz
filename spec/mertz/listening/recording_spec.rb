# typed: false
# frozen_string_literal: true

module Mertz
  module Listening
    RSpec.describe Recording do
      it "reads a sound file at the rate the recognizer needs" do
        skip "ffmpeg isn't installed" unless Common::Programs.find("ffmpeg")
        in_folder do |folder|
          path = File.join(folder, "note.wav")
          Tabs::Export.write(tab_of([[0, 48, 69]]), path:)
          recording = Recording.load(path)
          expect(recording.title).to eq("note")
          expect(recording.samples.size.fdiv(Recording::RATE)).to be_within(0.1).of(2.5)
        end
      end

      it "downloads by address or by a YouTube video's id" do
        asked = []
        allow(Common::Programs).to receive(:run) do |_, arguments, **|
          asked << arguments.last
          raise Error, "stopped before downloading"
        end

        ["https://example.com/a", "abcdefghijk"].each do |source|
          expect { Recording.load(source) }.to raise_error(Error, /stopped/)
        end

        expect(asked).to(
          eq(
            ["https://example.com/a", "https://www.youtube.com/watch?v=abcdefghijk"]
          )
        )
      end

      it "explains a file that isn't there" do
        expect { Recording.load("nothing here.mp3") }.to raise_error(Error, /no such file/)
      end
    end
  end
end
