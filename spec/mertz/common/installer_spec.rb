# typed: false
# frozen_string_literal: true

module Mertz
  module Common
    RSpec.describe Installer do
      before { allow(Process).to(receive(:uid).and_return(501)) }

      it "is nil where there is none that it knows" do
        with_programs({}) { expect(Installer.here).to(be_nil) }
      end

      {
        "brew" => ["brew install ffmpeg", "brew install yt-dlp"],
        "apt-get" => ["sudo apt-get install -y ffmpeg", "sudo apt-get install -y yt-dlp"],
        "dnf" => ["sudo dnf install -y ffmpeg-free", "sudo dnf install -y yt-dlp"],
        "pacman" => ["sudo pacman -S --needed --noconfirm ffmpeg", "sudo pacman -S --needed --noconfirm yt-dlp"]
      }.each do |name, commands|
        it "says how to ask #{name}" do
          with_programs(name => "") do
            installer = Installer.here
            expect(%w[ffmpeg yt-dlp].map { |program| installer.command(program).join(" ") }).to(eq(commands))
          end
        end
      end

      it "leaves sudo out for root" do
        allow(Process).to(receive(:uid).and_return(0))
        expect(Installer.new("apt-get").command("ffmpeg")).to(eq(%w[apt-get install -y ffmpeg]))
      end

      it "runs the command, and says whether the program is there" do
        with_programs("sudo" => "\"$@\"", "dnf" => installs) do |folder|
          expect(Installer.here.install("ffmpeg")).to(be(true))
          expect(asked(folder)).to(eq(["sudo dnf install -y ffmpeg-free", "dnf install -y ffmpeg-free"]))
        end
      end

      it "doesn't take the installer's word for it" do
        with_programs("brew" => "exit 0") { expect(Installer.here.install("ffmpeg")).to(be(false)) }
      end

      it "goes on if there is no sudo" do
        with_programs("apt-get" => installs) { expect(Installer.here.install("ffmpeg")).to(be(false)) }
      end
    end
  end
end
