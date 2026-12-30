# typed: false
# frozen_string_literal: true

module Mertz
  RSpec.describe CLI::Preparing do
    include(CLIHelpers)

    # The gems that are there. One is enough.
    let(:gems) { [] }

    # What the web answers.
    let(:response) {
      Net::HTTPOK.new("1.1", "200", "OK").tap { |ok| allow(ok).to(receive(:body).and_return("model")) }
    }

    around do |example|
      in_folder do |home|
        @home = home
        example.run
      end
    end

    before do
      checksum = Digest::SHA256.hexdigest("model")
      stub_const("Mertz::Listening::Recognizer::MODEL", File.join(@home, "basic-pitch.onnx"))
      stub_const("Mertz::Listening::Setup::CHECKSUM", checksum)
      stub_const("Mertz::Listening::Piano::FOLDER", File.join(@home, "transkun"))
      stub_const("Mertz::Listening::Piano::Files::CHECKSUMS", {"a.onnx" => checksum, "b.f32" => checksum})
      stub_const("Mertz::Scanning::Files::FOLDER", File.join(@home, "copista"))
      stub_const("Mertz::Scanning::Files::CHECKSUMS", {"c.onnx" => checksum})
      allow(Net::HTTP).to(receive(:get_response) { response })
      allow(Gem::Specification).to(receive(:find_all_by_name).with("onnxruntime") { gems })
      allow(Common::Programs).to(receive(:run)) { gems << :onnxruntime }
      allow(Process).to(receive(:uid).and_return(501))
    end

    # Runs mertz with somebody at a terminal who types this.
    def typing(text, *words)
      input = $stdin
      $stdin = StringIO.new(text)
      allow($stdin).to(receive(:tty?).and_return(true))
      run(*words)
    ensure
      $stdin = input
    end

    # Runs mertz in a script.
    def alone(*words)
      input = $stdin
      $stdin = StringIO.new("y\n")
      run(*words)
    ensure
      $stdin = input
    end

    def saved = Dir.glob("**/*", base: @home).select { |path| File.file?(File.join(@home, path)) }

    it "gets everything after one yes, and has nothing to do the second time" do
      with_programs("brew" => installs) do |folder|
        status, printed, problem = typing("y\n", "setup")
        expect([status, problem]).to(eq([0, ""]))
        expect(printed).to(start_with("Tabs from MIDI files and scores need none of this."))
        expect(printed.scan("[y/N]").size).to(eq(1))
        expect(printed).to(
          include(
            "ffmpeg       missing",
            "Installing the gem onnxruntime (up to 13 MB)",
            "basic-pitch (230 KB)",
            "Transkun (59 MB)",
            "copista (123 MB)"
          )
        )
        expect(printed).to(end_with("Everything is there.\n"))
        expect(asked(folder)).to(eq(["brew install ffmpeg", "brew install yt-dlp", "brew install poppler"]))
        expect(saved).to(contain_exactly("basic-pitch.onnx", "transkun/a.onnx", "transkun/b.f32", "copista/c.onnx"))

        status, printed, = alone("setup")
        expect([status, printed]).to(match([0, /there.*Everything is there/m]))
        expect(printed).not_to(include("missing", "Downloading"))
        expect(asked(folder).size).to(eq(3))
        expect(Net::HTTP).to(have_received(:get_response).exactly(4).times)
      end
    end

    it "shows a command with sudo, and doesn't run it without a yes" do
      with_programs("sudo" => "\"$@\"", "apt-get" => installs) do |folder|
        status, printed, = typing("\n", "setup")
        expect(status).to(eq(1))
        expect(printed).to(
          include(
            "  sudo apt-get install -y ffmpeg\n  sudo apt-get install -y yt-dlp\n  sudo apt-get install -y poppler-utils\nRun this now?"
          )
        )
        expect(printed).to(include("yt-dlp: without it, no recordings from the web. To get it: sudo apt-get install"))
        expect(asked(folder)).to(be_empty)
        # The rest doesn't wait for that.
        expect(saved.size).to(eq(4))
      end
    end

    it "asks nothing without a terminal, prints the commands and gets the rest" do
      with_programs("brew" => installs) do |folder|
        status, printed, = alone("setup")
        expect(status).to(eq(1))
        expect(printed).to(include("brew install ffmpeg"))
        expect(printed).not_to(include("[y/N]"))
        expect(asked(folder)).to(be_empty)
        expect(saved.size).to(eq(4))
      end
    end

    it "installs without a question with --yes" do
      with_programs("sudo" => "\"$@\"", "pacman" => installs) do |folder|
        status, printed, = alone("setup", "--yes")
        expect(status).to(eq(0))
        expect(printed).to(include("  sudo pacman -S --needed --noconfirm ffmpeg"))
        expect(printed).not_to(include("[y/N]"))
        expect(asked(folder)).to(include("pacman -S --needed --noconfirm yt-dlp"))
      end
    end

    it "changes nothing with --check" do
      with_programs("brew" => installs) do |folder|
        status, printed, = typing("y\n", "setup", "--check")
        expect(status).to(eq(1))
        expect(printed).to(include("Transkun: without it, no --piano. To get it: mertz setup"))
        expect([asked(folder), saved, gems]).to(all(be_empty))
        expect(Net::HTTP).not_to(have_received(:get_response))
      end
    end

    it "says where to get the programs if it doesn't know the system" do
      with_programs({}) do
        status, printed, = typing("y\n", "setup")
        expect(status).to(eq(1))
        expect(printed).to(include("Get it from https://ffmpeg.org", "Get it from https://github.com/yt-dlp/yt-dlp"))
        expect(printed).not_to(include("[y/N]"))
      end
    end

    it "goes on with the rest if something fails" do
      allow(Common::Programs).to(receive(:run).and_raise(Error, "ruby could not install onnxruntime: no room"))
      # It has one of the two.
      with_programs("brew" => "case \"$2\" in ffmpeg) exit 1 ;; esac\n#{installs}") do
        status, printed, = typing("yes\n", "setup")
        expect(status).to(eq(1))
        expect(printed).to(include("Could not install ffmpeg.", "no room"))
        expect(printed[/^Missing:.*/m].lines.map { |line| line[/^  (\S+):/, 1] }.compact).to(eq(%w[ffmpeg onnxruntime]))
        expect(saved.size).to(eq(4))
      end
    end

    context "without a network" do
      before { allow(Net::HTTP).to(receive(:get_response).and_raise(SocketError, "no luck")) }

      it "says what is missing and what doesn't work without it" do
        with_programs("ffmpeg" => "", "yt-dlp" => "") do
          status, printed, = alone("setup")
          expect(status).to(eq(1))
          expect(printed).to(include("Could not download the basic-pitch model: no luck", "Could not download"))
          expect(printed).to(include("Transkun: without it, no --piano. To try again: mertz setup"))
        end
      end
    end

    it "only names MP3 files if nothing else writes them" do
      with_programs({}) { expect(alone("setup", "--check")[1]).to(include("no recordings or MP3 files.")) }
      with_programs("lame" => "") {
        expect(alone("setup", "--check")[1]).to(include("ffmpeg: without it, no recordings."))
      }
    end

    it "keeps standard output clean for --json" do
      with_programs("brew" => "echo chatter\n#{installs}") do
        status, printed, problem = alone("setup", "--yes", "--json")
        expect(status).to(eq(0))
        expect(JSON.parse(printed).map { |need| need["here"] }).to(eq([true] * 7))
        expect(problem).to(include("Downloading Transkun"))
      end
    end

    it "turns down options and words that make no sense" do
      expect(run("setup", "--yes", "--check")[2]).to(include("don't go together"))
      expect(run("setup", "everything")[0]).to(eq(1))
      expect(run("setup", "--bpm", "60")[2]).to(include("does nothing with mertz setup"))
    end
  end
end
