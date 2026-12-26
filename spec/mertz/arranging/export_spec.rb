# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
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

      describe TabPage do
        # Prawn writes each piece of text as hexadecimal.
        def words_of(pdf)
          pdf.scan(/<(\h+)> Tj/).map { |hex,| [hex].pack("H*").force_encoding("Windows-1252") }
        end

        it "prints every fret and the title" do
          words = words_of(TabPage.new(tab).to_pdf)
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
          song = Midi.read(midi_of([[0, 48, 60]]))
          converter = Converter.new(song, title: "x")
          marked = converter.tab(tuning: "standard", markings: Markings.new(cues: [cue]))
          expect(words_of(TabPage.new(marked).to_pdf)).to include("ff", "Lento")
        end

        it "runs over several pages" do
          long = Array.new(400) { |index| [index * 24, index * 24 + 24, 60 + index % 5] }
          expect(TabPage.new(tab_of(long)).to_pdf.scan(%r{/Type /Page\b}).size).to be > 1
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
          expect { Export.check(["a.mp3"]) }.to raise_error(Error, /lame or ffmpeg/)
        end

        it "refuses other extensions" do
          expect { Export.check(["a.docx"]) }.to raise_error(Error, /use one of/)
        end
      end
    end

    RSpec.describe TabPage do
      it "prints a heading in letters that the font lacks, next to a tempo" do
        tab = tab_of([[0, BAR, 64], [BAR, 2 * BAR, 65]])
        cues = [0, BAR].map { |tick| Cue.new(tick:, words: "Мoderato ♩") }
        marked = Tab.new(
          title: tab.title,
          result: tab.result,
          measures: tab.measures,
          key: tab.key,
          grids: tab.grids,
          clock: Clock.new([[0, 60.0], [BAR, 120.0]]),
          markings: Markings.new(cues:),
          note_count: 2,
          corrected: 0
        )
        expect(TabPage.new(marked).to_pdf).to start_with("%PDF")
      end
    end
  end
end
