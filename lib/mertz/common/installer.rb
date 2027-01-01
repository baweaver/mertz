# typed: strict
# frozen_string_literal: true

module Mertz
  module Common
    # The program that installs others on this system, such as Homebrew.
    class Installer
      extend T::Sig

      SUDO = "sudo"

      # Program => how to ask it. The question whether to do it comes before that, so none of them asks again.
      KNOWN = T.let(
        {
          "brew" => %w[brew install],
          "apt-get" => [SUDO, "apt-get", "install", "-y"],
          "dnf" => [SUDO, "dnf", "install", "-y"],
          "pacman" => [SUDO, "pacman", "-S", "--needed", "--noconfirm"]
        }.freeze,
        T::Hash[String, T::Array[String]]
      )

      # Where a package isn't called what its program is. Fedora has FFmpeg without the parts that are patented.
      PACKAGES = T.let(
        {
          "brew" => {"pdftoppm" => "poppler"},
          "apt-get" => {"pdftoppm" => "poppler-utils"},
          "dnf" => {"ffmpeg" => "ffmpeg-free", "pdftoppm" => "poppler-utils"},
          "pacman" => {"pdftoppm" => "poppler"}
        }.freeze,
        T::Hash[String, T::Hash[String, String]]
      )

      # The one that is on the PATH, or nil if none of them is.
      T::Sig::WithoutRuntime.sig { returns(T.nilable(Installer)) }
      def self.here
        name = KNOWN.keys.find { |one| Programs.find(one) }
        new(name) if name
      end

      T::Sig::WithoutRuntime.sig { params(name: String).void }
      def initialize(name)
        @name = name
      end

      # What to type to get a program. Whoever is root already, as in a container, may have no sudo.
      T::Sig::WithoutRuntime.sig { params(program: String).returns(T::Array[String]) }
      def command(program)
        words = [*KNOWN.fetch(@name), PACKAGES.dig(@name, program) || program]
        Process.uid.zero? ? words - [SUDO] : words
      end

      # Runs it where the user can see it and type a password. What it prints isn't an answer of Mertz, so it goes to
      # standard error. Returns whether the program is there now.
      T::Sig::WithoutRuntime.sig { params(program: String).returns(T::Boolean) }
      def install(program)
        T.unsafe(Kernel).system(*command(program), out: :err)
        !Programs.find(program).nil?
      end
    end
  end
end
