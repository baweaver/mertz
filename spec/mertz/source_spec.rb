# typed: false
# frozen_string_literal: true

module Mertz
  RSpec.describe Source do
    let(:minuet) { fixture("minuet.musicxml") }

    it "reads a score, with a track for each staff" do
      source = Source.open(minuet)
      expect(source.title).to eq("minuet")
      expect(source.song.tracks.size).to eq(2)
      expect(source.song.notes.size).to eq(Scores::Score.new(minuet).notes.size)
      expect(source.song.meters).to eq([[0, 3, 4]])
    end

    it "prints the title of a score, and a file name without its hyphens" do
      expect(Source.open(minuet).heading).to eq("Minuet in G")
      song = Source.open(minuet).song
      expect(Source.new(title: "grieg-waltz_op12", song:).heading).to eq("grieg waltz op12")
      expect(Source.new(title: "Valse-Caprice by Grieg", song:).heading).to eq("Valse-Caprice by Grieg")
    end

    it "says who wrote it, on every tab" do
      source = Source.open(minuet)
      credits = Scores::Credits.new(composer: "Christian Petzold")
      signed = Source.new(title: "minuet", song: source.song, credits:)
      expect(Maker.new(signed).tab.composer).to eq("Christian Petzold")
      expect(Maker.new(signed.excerpt(1..2)).tab.composer).to eq("Christian Petzold")
    end

    it "finds the pickup of a score" do
      full = "C4:1 D4:1 E4:1"
      expect(Songs::FromScore.pickup(score("G4:1", full, beats: 3))).to eq(1.0)
      expect(Songs::FromScore.pickup(score(full, full, beats: 3))).to eq(0.0)
    end

    it "takes only recordings from the web" do
      ["https://example.com/a.mid", "https://example.com/a.MusicXML"].each do |address|
        expect { Source.open(address) }.to raise_error(Error, /Download #{address}/)
      end
    end

    describe "of a recording" do
      around { |example| in_folder { |folder| Dir.chdir(folder) { example.run } } }

      before { File.write("a.mp3", "") }

      it "refuses a tempo or a meter where it finds them itself" do
        [{sections: true, bpm: 60.0}, {sections: true, meter: [4, 4]}, {piano: true, bpm: 60.0}].each do |given|
          expect { Source.open("a.mp3", **given) }.to raise_error(Error, /Leave out --bpm and --meter/)
        end
      end

      it "takes a tempo for a score, which --sections does nothing for" do
        expect(Source.open(minuet, sections: true, bpm: 60.0).song.notes).not_to be_empty
      end

      it "refuses a tempo that is none" do
        [0.0, -60.0, 9000.0, Float::NAN].each do |bpm|
          expect { Source.open("a.mp3", bpm:) }.to raise_error(Error, /--bpm goes from 10 to 600/)
        end
      end

      it "asks for a second recording that is there" do
        expect { Source.open("a.mp3", sections: true, beside: "nosuch-file") }.to(
          raise_error(Error, /nosuch-file is not a file/)
        )
      end

      it "says so if it hears no notes" do
        recording = Listening::Recording.new(title: "a", samples: Array.new(20 * Listening::Recording::RATE, 0.01))
        frames = Listening.frames_of([], length: 20.0)
        allow(Listening::Setup).to(receive(:new).and_return(double(prepare: nil)))
        allow(Listening::Recording).to(receive(:load).and_return(recording))
        allow(Listening::Recognizer).to(receive(:new).and_return(instance_double(Listening::Recognizer, frames:)))
        expect { Source.open("a.mp3", sections: true) }.to(raise_error(Error, /no notes heard/))
      end

      # A piano that plays the second half much louder. Only the model and the file are left out.
      it "writes how loud a piano is" do
        notes = Array.new(80) { |at|
          Listening::Piano::Note.new(
            pitch: 60 + at % 5,
            start: at * 0.25,
            stop: at * 0.25 + 0.24,
            velocity: 80,
            begins: true,
            ends: true
          )
        }
        rate = Listening::Piano::RATE
        samples = Array.new(20 * rate) { |at| at < 10 * rate ? 0.02 : 0.4 }
        recording = Listening::Recording.new(title: "a", samples:, rate:)
        allow(Listening::Setup).to(receive(:new).and_return(double(prepare: nil)))
        allow(Listening::Piano::Files).to(receive(:new).and_return(double(prepare: nil)))
        allow(Listening::Recording).to(receive(:load).and_return(recording))
        allow(Listening::Piano).to(receive(:new).and_return(double(call: notes)))
        source = Source.open("a.mp3", sections: true, piano: true)
        changes = source.song.dynamics_of
        names = Listening::Sections::Loudness::NAMES
        expect(changes.map { |_, name| names.index(name) }.each_cons(2).map { |one, other| other <=> one }).to(eq([1]))
        expect(source.reading.grid.time_at(changes.last.first)).to(be_within(2.0).of(10.0))
      end

      describe "without options" do
        # Eighths for as long as it is said, with a bass on every fourth of them.
        def eighths(count, length:, from: 0.0)
          Array.new(count) { |at|
            [at % 4 == 0 ? 45 : 60 + at % 5, from + at * length, from + (at + 0.9) * length]
          }
        end

        def opened(notes, here: false, **options)
          frames = Listening.frames_of(notes, length: notes.last.last + 0.5)
          transcription = Listening::Transcription.new(frames, title: "a", bpm: options[:bpm])
          @listener = double(call: transcription)
          allow(Listening::Setup).to(receive(:new).and_return(double(prepare: nil)))
          allow(Listening::Piano::Files).to(receive(:new).and_return(double(here?: here)))
          allow(Listening::Piano).to(receive(:new).and_return(:model))
          allow(Listening::Listener).to(receive(:new).and_return(@listener))
          Source.open("a.mp3", **options)
        end

        it "gives each part its own tempo where the speed changes, unless somebody counted" do
          notes = eighths(60, length: 0.28) + eighths(80, length: 0.2, from: 60 * 0.28)
          source = opened(notes)
          slow, *, fast = source.song.tempos.map(&:last)
          expect(fast / slow).to(be_within(0.1).of(0.28 / 0.2))
          expect(source.findings.last).to(include("changes its speed", "--bpm"))
          expect(source.guessed_bpm).to(be_nil)
          expect(opened(notes, bpm: 100.0).song.tempos.size).to(eq(1))
        end

        it "keeps one tempo where there is one" do
          source = opened(eighths(120, length: 0.25))
          expect([source.song.tempos.size, source.findings.size]).to(eq([1, 1]))
          expect(source.guessed_bpm).not_to(be_nil)
        end

        it "tries the model for pianos only if it is there and nobody minds" do
          opened(eighths(30, length: 0.25), here: true)
          expect(Listening::Listener).to(have_received(:new).with(piano: :model))
          opened(eighths(30, length: 0.25), here: true, piano: false)
          expect(Listening::Listener).to(have_received(:new).with(piano: nil))
        end

        it "says once what mertz setup would bring, and downloads nothing" do
          expect(opened(eighths(30, length: 0.25)).findings).to(contain_exactly(include("mertz setup", "59 MB")))
          expect(opened(eighths(30, length: 0.25), piano: false).findings).to(be_empty)
        end

        it "arranges what no hand could play as it was heard" do
          wide = Array.new(40) { |at| [[40, 41, 42, 86][at % 4], at / 4 * 1.0, at / 4 * 1.0 + 0.9] }
          tab = Maker.new(opened(wide)).tab
          expect(tab.result.dropped).to(be_empty)
          expect(Arranging::Comparison.reachable?(tab)).to(be(true))
        end
      end

      # Only the models and the files are left out.
      it "hears another recording beside a piano with the model for all others" do
        random = Random.new(1)
        tune = Array.new(60) { |at| [60 + random.rand(12), at * 0.3, at * 0.3 + 0.28] }
        notes = tune.map { |pitch, start, stop|
          Listening::Piano::Note.new(pitch:, start:, stop:, velocity: 80, begins: true, ends: true)
        }
        recording = Listening::Recording.new(title: "a", samples: Array.new(19 * 1_000, 0.1), rate: 1_000)
        setup = double(prepare: nil)
        recognizer = instance_double(Listening::Recognizer, frames: Listening.frames_of(tune, length: 19.0))
        allow(Listening::Setup).to(receive(:new).and_return(setup))
        allow(Listening::Piano::Files).to(receive(:new).and_return(double(prepare: nil)))
        allow(Listening::Recording).to(receive(:load).and_return(recording))
        allow(Listening::Piano).to(receive(:new).and_return(double(call: notes)))
        allow(Listening::Recognizer).to(receive(:new).and_return(recognizer))
        allow(Listening::Sections::Performance).to(receive(:of).and_call_original)
        expect(Source.open("a.mp3", piano: true, beside: "a.mp3").song.notes.size).to(be >= 60)
        expect(Listening::Sections::Performance).to(have_received(:of).with(notes, hash_including(beside: be_truthy)))
        expect(setup).to(have_received(:prepare).with("a.mp3", piano: false).twice)
      end
    end

    it "knows a MIDI file by what is in it" do
      in_folder do |folder|
        path = File.join(folder, "tune")
        File.binwrite(path, midi_of([[0, 48, 60]]))
        expect([Source.kind_of(path), Source.open(path).song.notes.size]).to eq([:midi, 1])
      end
    end

    it "doesn't try to hear a text, whatever it is called" do
      allow(Listening::Setup).to receive(:new)
      in_folder do |folder|
        %w[notes.csv notes song.mp3].each do |name|
          File.write(path = File.join(folder, name), "bar,note\n1,C4 à la carte\n")
          expect { Source.open(path) }.to raise_error(Error, /isn't music that Mertz can read/)
        end

        File.binwrite(path = File.join(folder, "sound"), "RIFF\x24\x00\x00\x00WAVEfmt ".b)
        expect(Source.kind_of(path)).to eq(:recording)
      end

      expect(Listening::Setup).not_to have_received(:new)
    end

    it "says what it reads when it gets something else, and doesn't try to hear it" do
      allow(Listening::Setup).to receive(:new)
      in_folder do |folder|
        path = File.join(folder, "scan.gpx")
        File.write(path, "BCFZ")
        expect { Source.open(path) }.to raise_error(Error, /isn't music that Mertz can read.*MusicXML scores/)
      end

      expect(Listening::Setup).not_to have_received(:new)
    end

    it "lets only those who ask for it install a gem" do
      allow(Listening::Setup).to receive(:new).and_raise(Error, "enough")
      in_folder do |folder|
        path = File.join(folder, "a.mp3")
        File.write(path, "")
        expect { Mertz.tab(path) }.to raise_error(Error, "enough")
        expect(Listening::Setup).to have_received(:new).with(install: false)
        expect { Source.open(path, install: true) }.to raise_error(Error, "enough")
        expect(Listening::Setup).to have_received(:new).with(install: true)
      end
    end

    it "takes the pickup of a score along, also where only some measures are wanted" do
      path = fixture("minuet.musicxml")
      source = Source.open(path)
      late = Source.new(title: "x", song: source.song.with_pickup(1))
      expect([late, late.excerpt(0..2), late.excerpt(1..2)].map(&:pickup)).to eq([1.0, 1.0, 0.0])
      expect(Maker.new(source, pickup: 1.0).tab.measures.first.length).to eq(BEAT)
      sung = Songs::FromScore.from(score("G4:1", "C4:1 D4:1 E4:1", beats: 3))
      expect(sung.pickup).to eq(BEAT)
    end

    it "says what it can take" do
      expect { Source.open("nothing") }.to raise_error(Error, /not a file or a web address/)
    end
  end
end
