# typed: false
# frozen_string_literal: true

require "digest"
require "tmpdir"

module Mertz
  module Listening
    RSpec.describe Piano do
      describe Fourier do
        it "tells two sounds apart that go through at once" do
          wave = -> (times) { Array.new(64) { |at| Math.sin(2 * Math::PI * times * at / 64) } }
          one, other = Fourier.new(64).powers(wave.call(5), wave.call(12))
          expect(one.each_with_index.max.last).to(eq(5))
          expect(other.each_with_index.max.last).to(eq(12))
          # A sine is half in one frequency and half in its mirror image.
          expect(one[5]).to(be_within(1e-6).of((64 / 2.0) ** 2))
          expect(one[12]).to(be_within(1e-6).of(0.0))
        end
      end

      describe Piano::Intervals do
        # Points for one key: [beginning, end] => how good a note there would be. Everything else is bad.
        def found(points, size: 6, from: nil)
          raw = Array.new(size) { |last| Array.new(size) { |first| points.fetch([first, last], -5.0) } }
          described_class.in(raw.flatten.pack("e*"), size:, keys: 1, from:).first
        end

        it "chooses the notes that are worth the most together" do
          expect(found({[0, 5] => 4.0, [0, 2] => 3.0, [3, 5] => 3.0})).to(eq([[0, 2], [3, 5]]))
          expect(found({[0, 5] => 7.0, [0, 2] => 3.0, [3, 5] => 3.0})).to(eq([[0, 5]]))
        end

        it "lets a note start where the last one ends, and be as short as a moment" do
          expect(found({[0, 2] => 1.0, [2, 4] => 1.0, [5, 5] => 1.0})).to(eq([[0, 2], [2, 4], [5, 5]]))
        end

        it "goes on from where the last stretch ended" do
          expect(found({[0, 2] => 1.0, [3, 5] => 1.0}, from: [3])).to(eq([[3, 5]]))
        end
      end

      describe Piano::Files do
        let(:contents) { "a file" }

        before do
          sum = Digest::SHA256.hexdigest("a file")
          stub_const("#{described_class}::CHECKSUMS", {"one.onnx" => sum, "two.f32" => sum})
          moved = Net::HTTPFound.new("1.1", "302", "Found").tap { |response| response["location"] = "/elsewhere" }
          here = Net::HTTPOK.new("1.1", "200", "OK")
          allow(here).to(receive(:body).and_return(contents))
          allow(Net::HTTP).to(receive(:get_response)) { |address| address.path == "/elsewhere" ? here : moved }
        end

        it "gets what is missing, and only that" do
          Dir.mktmpdir do |folder|
            files = described_class.new(folder:)
            expect { files.prepare }.to(output(/Downloading Transkun/).to_stderr)
            expect(Dir.children(folder)).to(contain_exactly("one.onnx", "two.f32"))
            expect { files.prepare }.not_to(output.to_stderr)
          end
        end

        context "when a file is damaged" do
          let(:contents) { "half a fi" }

          it "doesn't keep it" do
            Dir.mktmpdir do |folder|
              expect { expect { described_class.new(folder:).prepare }.to(output.to_stderr) }.to(
                raise_error(Error, /damaged/)
              )
              expect(Dir.children(folder)).to(be_empty)
            end
          end
        end
      end

      # These need the model, which isn't part of Mertz.
      describe "with the model" do
        before { skip("Transkun isn't here") unless described_class.here? }

        def numbers(name) = File.binread(File.join(described_class::FOLDER, name)).unpack("e*")

        it "reads sound as the model was taught to" do
          skip("its example isn't here") unless File.file?(File.join(described_class::FOLDER, "ref3b_audio.f32"))
          rows = Piano::Spectrum.new(described_class::FOLDER).call(numbers("ref3b_audio.f32"))
          expect(rows.flatten.zip(numbers("ref3b_features.f32")).map { |one, other| (one - other).abs }.max).to(
            be < 1e-4
          )
        end

        it "hears notes that go on from one stretch into the next" do
          # Two notes with overtones that fade, the second one across the border at eight seconds.
          tone = lambda do |time, start, pitch|
            next 0.0 if time < start

            hertz = 440.0 * 2 ** ((pitch - 69) / 12.0)
            (1..6).sum { |over| Math.sin(2 * Math::PI * hertz * over * time) / over ** 1.5 } *
              Math.exp(-(time - start) * 0.7)
          end

          samples = Array.new(11 * described_class::RATE) { |at|
            time = at.fdiv(described_class::RATE)
            0.15 * (tone.call(time, 1.0, 60) + tone.call(time, 6.5, 67))
          }
          piano = described_class.new
          tried = piano.try(samples, time: piano.times(samples)[1])
          expect(tried.map(&:pitch)).to(include(60, 67))
          notes = piano.call(samples)
          expect(notes.map(&:start)).to(eq(described_class.new.call(samples).map(&:start)))
          expect(notes.map(&:pitch)).to(include(60, 67))
          second = notes.select { |note| note.pitch == 67 }
          expect(second.size).to(eq(1))
          expect(second.first.start).to(be_within(0.05).of(6.5))
        end
      end
    end
  end
end
