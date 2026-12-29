# typed: false
# frozen_string_literal: true

module Mertz
  module Tabs
    RSpec.describe "Exports" do
      let(:notes) {
        [
          [0, 96, 45],
          [0, 48, 69],
          [48, 96, 72],
          [96, 112, 71],
          [112, 128, 69],
          [128, 144, 68],
          [144, 192, 69],
          [192, 384, 45]
        ]
      }
      let(:tab) { tab_of(notes, title: "Étude (test)") }

      describe Page do
        # Prawn writes each piece of text as hexadecimal.
        def words_of(pdf)
          pdf.scan(/<(\h+)> Tj/).map { |hex,| [hex].pack("H*").force_encoding("Windows-1252") }
        end

        it "prints every fret and the title" do
          words = words_of(Page.new(tab).to_pdf)
          frets = tab
            .steps
            .flat_map { |step|
              step.shape.places.map { |_, _, fret| fret.to_s }
            }
            .tally
          frets.each { |fret, count| expect(words.count(fret)).to be >= count }
          expect(words).to include("Étude (test)".encode("Windows-1252"))
        end

        it "prints the dynamics and words" do
          cue = Cue.new(tick: 0, dynamic: "ff", words: "Lento")
          song = Songs::Midi.read(midi_of([[0, 48, 60]]))
          converter = Arranging::Converter.new(song, title: "x")
          marked = converter.tab(tuning: "standard", markings: Markings.new(cues: [cue]))
          expect(words_of(Page.new(marked).to_pdf)).to include("ff", "Lento")
        end

        it "prints the meter, the tempo and the composer" do
          words = words_of(Page.new(tab.by("Edvard Grieg")).to_pdf)
          expect(words).to include("4", "= 60", "Edvard Grieg")
        end

        it "prints a name for a title in letters that it lacks" do
          expect(words_of(Page.new(tab_of(notes, title: "夜")).to_pdf)).to include("Guitar tab")
        end

        it "runs over several pages" do
          long = Array.new(400) { |index| [index * 24, index * 24 + 24, 60 + index % 5] }
          expect(Page.new(tab_of(long)).to_pdf.scan(%r{/Type /Page\b}).size).to be > 1
        end
      end

      describe Synth do
        # Measures the pitch by finding how far the wave has to shift to match itself.
        [40, 52, 64, 76].each do |pitch|
          it "plays note #{pitch} in tune" do
            wav = Synth.new(tab_of([[0, 96, pitch]])).to_wav
            samples = wav.byteslice(44..).unpack("s<*")[4000, 9000]
            period = Synth::RATE / (440.0 * 2 ** ((pitch - 69) / 12.0))
            match = -> (shift) {
              (0...5000).sum { |index|
                samples[index] * samples[index + shift]
              }
            }
            # many periods at once, for precision
            spans = (3500 / period).floor
            near, slack = (spans * period).round, (period / 3).ceil
            best = ((near - slack)..(near + slack)).max_by(&match)
            expect(1200 * Math.log2(spans * period / best)).to be_within(8).of(0)
          end
        end

        it "has more of every note than of the one an octave above it" do
          weak = (40..83).reject { |pitch|
            samples = Synth.new(tab_of([[0, 48, pitch]])).to_wav.byteslice(44..).unpack("s<*")[200, 4000]
            own, above = [1, 2].map { |times|
              turn = 2 * Math::PI * times * 440.0 * 2 ** ((pitch - 69) / 12.0) / Synth::RATE
              [:cos, :sin].sum { |wave|
                samples.each_with_index.sum { |sample, at| sample * Math.public_send(wave, turn * at) } ** 2
              }
            }
            own > above
          }
          expect(weak).to be_empty
        end

        # The energy of everything between two seconds.
        def energy(tab, from, to)
          samples = Synth.new(tab).to_wav.byteslice(44..).unpack("s<*")
          expect(samples.map(&:abs).max).to(be < 32_767)
          samples[(from * Synth::RATE).round...(to * Synth::RATE).round].sum { |sample| sample ** 2 }
        end

        it "gets louder where the score does" do
          notes = Array.new(16) { |beat| [beat * BEAT, beat * BEAT + BEAT, 64] }
          song = blank_song.with(
            tracks: [notes],
            dynamics: [[[0, "p"], [2 * BAR, "f"]]],
            hairpins: [[0, "crescendo"], [2 * BAR, "stop"]]
          )
          tab = Arranging::Converter.call(song, title: "x", tuning: "standard")
          soft, middle, loud = [0, 4, 8].map { |second| energy(tab, second, second + 1) }
          # Half as loud has a quarter of the energy.
          expect(loud.fdiv(soft)).to be_within(0.2).of(4)
          expect(middle).to be_between(1.5 * soft, loud / 1.5)
        end

        it "brushes over the strings that one finger has to pluck" do
          chord = [40, 47, 52, 56, 59, 64].map { |pitch| [BAR, 2 * BAR, pitch] }
          notes = Synth.new(tab_of([[0, BAR, 64], *chord])).instance_variable_get(:@notes).last(6)
          starts = notes.sort_by(&:pitch).map { |note| (note.start - 4).round(3) }
          expect(starts).to eq([-0.024, -0.012, 0, 0, 0, 0])
        end

        it "lasts as long as the music" do
          wav = Synth.new(tab).to_wav
          expect(wav[4, 4].unpack1("V")).to eq(wav.bytesize - 8)
          expect((wav.bytesize - 44) / 2.0 / Synth::RATE).to be_within(0.1).of(8 + Synth::TAIL)
        end
      end

      describe Export do
        {
          "txt" => "Étude",
          "pdf" => "%PDF",
          "musicxml" => "<?xml",
          "wav" => "RIFF"
        }.each do |kind, start|
          it "writes .#{kind}" do
            in_folder do |folder|
              path = File.join(folder, "a.#{kind}")
              Export.write(tab, path:)
              expect(File.binread(path)).to start_with(start.b)
            end
          end
        end

        it "writes .mp3 when there is an encoder" do
          skip "lame or ffmpeg isn't installed" unless Export.mp3?
          in_folder do |folder|
            path = File.join(folder, "a.mp3")
            Export.write(tab, path:)
            expect(File.size(path)).to be > 10_000
          end
        end

        it "says what to install when there is none" do
          allow(ENV).to receive(:fetch).and_call_original
          allow(ENV).to receive(:fetch).with("PATH", "").and_return("")
          expect { Export.check(["a.mp3"]) }.to raise_error(Error, /lame or ffmpeg.*mertz setup/)
        end

        it "says beforehand where it can't write" do
          in_folder do |folder|
            Dir.mkdir(File.join(folder, "tab.txt"))
            Dir.mkdir(File.join(folder, "closed"), 0o500)
            expect { Export.check([File.join(folder, "no", "a.txt")]) }.to raise_error(Error, /no folder/)
            expect { Export.check([File.join(folder, "tab.txt")]) }.to raise_error(Error, /is a folder/)
            expect { Export.check([File.join(folder, "closed", "a.txt")]) }.to raise_error(Error, /may not write/)
          end
        end

        it "refuses other extensions" do
          expect { Export.check(["a.docx"]) }.to raise_error(Error, /use one of/)
        end
      end
    end
  end
end
