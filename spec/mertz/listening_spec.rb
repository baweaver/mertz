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

    RSpec.describe BeatFinder do
      def pulse(bpm, count: 32)
        Array.new(count) do |index|
          start = 0.5 + index * 60.0 / bpm
          HeardNote.new(pitch: 60, start:, stop: start + 0.3, attack: 0.9, loudness: 0.8)
        end
      end

      [72, 96, 132].each do |bpm|
        it "finds #{bpm} beats a minute" do
          expect(BeatFinder.new(pulse(bpm)).bpm).to be_within(2).of(bpm)
        end
      end

      it "puts the beats on the notes" do
        notes = pulse(90)
        beats = BeatFinder.new(notes).beats
        far = notes.map { |note| beats.map { |beat| (beat - note.start).abs }.min }
        expect(far.max).to be < 0.05
      end

      it "takes a tempo it is given" do
        expect(
          BeatFinder
            .new(pulse(120), bpm: 60.0)
            .beats
            .each_cons(2)
            .map { |one, other| other - one }
        )
          .to all(be_within(0.1).of(1.0))
      end
    end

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

    RSpec.describe Transcription do
      it "keeps loose timing off the fine grids" do
        late = [0.0, 0.05, -0.04, 0.03, 0.06, 0.0]
        notes = late.each_with_index.map { |by, index|
          start = 0.5 + index * 0.5 + by
          [index.even? ? 48 : 64, start, start + 0.4]
        }
        song = Transcription
          .new(Listening.frames_of(notes), title: "loose", bpm: 60.0)
          .song
        starts = song.notes.map(&:first).sort
        expect(starts.each_cons(2).map { |one, other| other - one }).to all(be >= 12)
      end

      it "writes a waltz in measures of three" do
        notes = Array.new(12) { |index|
          [index % 3 == 0 ? 48 : 64, 0.5 + index * 0.6, 1.0 + index * 0.6]
        }
        song = Transcription
          .new(Listening.frames_of(notes, length: 9.0), title: "waltz", bpm: 100.0)
          .song(beats: 3, beat_type: 4)
        starts = Arranging::Midi.quantise(song.notes).first.map(&:first)
        expect(starts).to eq((0..11).map { |beat| beat * 48 })
        expect(song.meters).to eq([[0, 3, 4]])
      end

      it "says when there is nothing to hear" do
        expect { Transcription.new(Listening.frames_of([]), title: "silence") }
          .to raise_error(Error, /no notes heard/)
      end
    end

    RSpec.describe Recording do
      it "reads a sound file at the rate the recognizer needs" do
        skip "ffmpeg isn't installed" unless Programs.find("ffmpeg")
        in_folder do |folder|
          path = File.join(folder, "note.wav")
          Arranging::Export.write(tab_of([[0, 48, 69]]), path:)
          recording = Recording.load(path)
          expect(recording.title).to eq("note")
          expect(recording.samples.size.fdiv(Recording::RATE)).to be_within(0.1).of(2.5)
        end
      end

      it "downloads by address or by a YouTube video's id" do
        asked = []
        allow(Programs).to receive(:run) do |_, arguments, **|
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

    RSpec.describe Setup do
      let(:contents) { "a model" }

      before do
        stub_const("Mertz::Listening::Setup::CHECKSUM", Digest::SHA256.hexdigest("a model"))
        response = Net::HTTPOK.new("1.1", "200", "OK")
        allow(response).to receive(:body).and_return(contents)
        allow(Net::HTTP).to receive(:get_response).and_return(response)
        allow(Programs).to receive(:find) { |name| "/bin/#{name}" }
        allow(Programs).to receive(:run)
        allow(Gem::Specification).to receive(:find_all_by_name).and_return([:installed])
      end

      # Runs the block with a path that has no model yet.
      def without_model = in_folder { |folder| yield File.join(folder, "new", "model.onnx") }

      it "saves the model, and leaves it alone the next time" do
        without_model do |model|
          expect { Setup.new(model:).prepare("a.mp3") }.to output(/Downloading/).to_stderr
          expect(File.read(model)).to eq("a model")
          expect { Setup.new(model:).prepare("a.mp3") }.not_to output.to_stderr
        end
      end

      it "installs the gem if it isn't there" do
        allow(Gem::Specification).to receive(:find_all_by_name).and_return([])
        without_model do |model|
          expect { Setup.new(model:).prepare("a.mp3") }.to output(/Installing/).to_stderr
          expect(Programs).to(
            have_received(:run).with(
              "gem",
              ["install", "onnxruntime"],
              purpose: String
            )
          )
        end
      end

      context "when the download is damaged" do
        let(:contents) { "half a mod" }

        it "saves nothing" do
          without_model do |model|
            expect { expect { Setup.new(model:).prepare("a.mp3") }.to output.to_stderr }
              .to raise_error(Error, /damaged/)
            expect(File.exist?(model)).to be(false)
          end
        end
      end

      it "says how to install a program, if the source needs it" do
        allow(Programs).to receive(:find) { |name| "/bin/#{name}" unless name == "yt-dlp" }
        without_model do |model|
          setup = Setup.new(model:)
          expect { setup.prepare("https://example.com") }
            .to raise_error(Error, /To get it: brew install yt-dlp/)
          expect { setup.prepare("a.mp3") }.to output(/Downloading/).to_stderr
        end
      end
    end

    # The whole way from sound to notes. It needs the model, which isn't part of Mertz.
    RSpec.describe Recognizer do
      it "hears what the synthesizer plays" do
        skip "the basic-pitch model isn't here" unless File.file?(Recognizer::MODEL)
        skip "ffmpeg isn't installed" unless Programs.find("ffmpeg")
        played = [[0, 48, 45], [48, 96, 52], [96, 144, 57], [144, 192, 60], [192, 288, 64]]
        in_folder do |folder|
          path = File.join(folder, "chord.wav")
          Arranging::Export.write(tab_of(played), path:)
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
