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

      it "installs the gem if it isn't there and it may" do
        allow(Gem::Specification).to receive(:find_all_by_name).and_return([])
        without_model do |model|
          expect { Setup.new(model:, install: true).prepare("a.mp3") }.to output(/Installing/).to_stderr
          expect(Common::Programs).to(
            have_received(:run).with(
              Gem.ruby,
              ["-S", "gem", "install", "onnxruntime", "--version", Setup::VERSIONS],
              purpose: String
            )
          )
        end
      end

      it "installs nothing for a library, and says what to add" do
        allow(Gem::Specification).to receive(:find_all_by_name).and_return([])
        without_model do |model|
          expect { Setup.new(model:).prepare("a.mp3") }.to(
            raise_error(Error, /to your Gemfile: gem "onnxruntime".*mertz setup/)
          )
          expect(Common::Programs).not_to have_received(:run)
        end
      end

      context "when the download is damaged" do
        let(:contents) { "half a mod" }

        it "saves nothing" do
          without_model do |model|
            expect { expect { Setup.new(model:).prepare("a.mp3") }.to output.to_stderr }
              .to raise_error(Error, /damaged/)
            expect(Dir.glob("#{File.dirname(model)}/*")).to be_empty
          end
        end
      end

      it "gets a model again that isn't whole" do
        without_model do |model|
          FileUtils.mkdir_p(File.dirname(model))
          File.write(model, "a mo")
          expect { Setup.new(model:).prepare("a.mp3") }.to output(/Downloading/).to_stderr
          expect(File.read(model)).to eq("a model")
        end
      end

      it "leaves nothing behind when it is stopped while it saves" do
        allow(File).to receive(:rename).and_raise(Interrupt)
        without_model do |model|
          expect { expect { Setup.new(model:).prepare("a.mp3") }.to output.to_stderr }.to raise_error(Interrupt)
          expect(Dir.children(File.dirname(model))).to be_empty
        end
      end

      it "doesn't get a model that a piano has no use for" do
        without_model do |model|
          expect { Setup.new(model:).prepare("a.mp3", piano: true) }.not_to output.to_stderr
        end
      end

      [OpenSSL::SSL::SSLError, EOFError, Net::HTTPBadResponse, SocketError].each do |trouble|
        it "explains trouble with the network, such as #{trouble}" do
          allow(Net::HTTP).to receive(:get_response).and_raise(trouble, "no luck")
          without_model do |model|
            expect { expect { Setup.new(model:).prepare("a.mp3") }.to output.to_stderr }
              .to raise_error(Error, /Could not download the basic-pitch model: no luck/)
          end
        end
      end

      it "says what gets a program, if the source needs it" do
        allow(Common::Programs).to receive(:find) { |name| "/bin/#{name}" unless name == "yt-dlp" }
        without_model do |model|
          setup = Setup.new(model:)
          expect { setup.prepare("https://example.com") }
            .to raise_error(Error, /Reading this takes yt-dlp\. To get what is missing: mertz setup/)
          expect { setup.prepare("a.mp3") }.to output(/Downloading/).to_stderr
        end
      end
    end
  end
end
