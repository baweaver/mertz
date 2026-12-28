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

      # A sound for as many channels as there are blocks, each from -1 to 1 at a time in seconds.
      def wav(folder, name: "sound.wav", channels: [])
        skip("ffmpeg isn't installed") unless Common::Programs.find("ffmpeg")
        rate = 8000
        data = Array.new(rate) { |at| channels.map { |wave| (wave.call(at.fdiv(rate)) * 32_767).round } }
        data = data.flatten.pack("s<*")
        format = [16, 1, channels.size, rate, rate * 2 * channels.size, 2 * channels.size, 16].pack("VvvVVvv")
        path = File.join(folder, name)
        File.binwrite(
          path,
          "RIFF#{[36 + data.size].pack("V")}WAVEfmt ".b + format + "data#{[data.size].pack("V")}".b + data
        )
        path
      end

      let(:tone) { -> (time) { 0.5 * Math.sin(2 * Math::PI * 440 * time) } }

      it "reads a file with a colon in its name" do
        in_folder do |folder|
          wav(folder, name: "Sor: Study.wav", channels: [tone])
          Dir.chdir(folder) { expect(Recording.load("Sor: Study.wav").title).to(eq("Sor: Study")) }
        end
      end

      it "hears two channels that cancel each other out" do
        in_folder do |folder|
          upside_down = -> (time) { -tone.call(time) }
          recording = Recording.load(wav(folder, channels: [tone, upside_down]))
          expect(recording.samples.max).to(be_within(0.05).of(0.5))
        end
      end

      it "hears nothing in silence or in faint noise" do
        random = Random.new(1)
        in_folder do |folder|
          [-> (_) { 0.0 }, -> (_) { random.rand(-0.0005..0.0005) }].each do |faint|
            expect { Recording.load(wav(folder, channels: [faint])) }.to(raise_error(Error, /no sound in it/))
          end
        end
      end

      it "finds what yt-dlp fetched among what its settings leave beside it" do
        in_folder do |folder|
          sound = wav(folder, channels: [tone])
          run = Common::Programs.method(:run)
          allow(Common::Programs).to(receive(:run)) do |name, arguments, purpose:|
            next run.call(name, arguments, purpose:) unless name == "yt-dlp"

            place = arguments[arguments.index("--output") + 1]
            File.write(place.sub("%(ext)s", "info.json"), "{}")
            FileUtils.cp(sound, place.sub("%(ext)s", "wav"))
            "something else\nA title\n#{place.sub("%(ext)s", "wav")}\n".b
          end

          expect(Recording.load("https://example.com/a").title).to(eq("A title"))
        end
      end

      it "halves its samples" do
        half = Recording.new(title: "a", samples: [0.1, 0.3, 0.5, 0.7], rate: 44_100).halved
        expect(half.samples).to(match([be_within(0.001).of(0.2), be_within(0.001).of(0.6)]))
        expect(half.rate).to(eq(22_050))
      end

      it "explains a file that isn't there" do
        expect { Recording.load("nothing here.mp3") }.to raise_error(Error, /no such file/)
      end
    end
  end
end
