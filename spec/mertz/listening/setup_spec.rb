# typed: false
# frozen_string_literal: true

module Mertz
  module Listening
    RSpec.describe Setup do
      let(:contents) { "a model" }

      before do
        stub_const("Mertz::Listening::Setup::CHECKSUM", Digest::SHA256.hexdigest("a model"))
        response = Net::HTTPOK.new("1.1", "200", "OK")
        allow(response).to receive(:body).and_return(contents)
        allow(Net::HTTP).to receive(:get_response).and_return(response)
        allow(Common::Programs).to receive(:find) { |name| "/bin/#{name}" }
        allow(Common::Programs).to receive(:run)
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
          expect(Common::Programs).to(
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
        allow(Common::Programs).to receive(:find) { |name| "/bin/#{name}" unless name == "yt-dlp" }
        without_model do |model|
          setup = Setup.new(model:)
          expect { setup.prepare("https://example.com") }
            .to raise_error(Error, /To get it: brew install yt-dlp/)
          expect { setup.prepare("a.mp3") }.to output(/Downloading/).to_stderr
        end
      end
    end
  end
end
