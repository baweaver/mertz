# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    # Gets what listening needs and Mertz can't include: a gem, a model and two programs.
    # It gets the model by itself the first time, and the gem if it may. It says how to install the others.
    class Setup
      extend T::Sig

      # The gem, and the versions of it that Mertz was tried with.
      GEM = "onnxruntime"
      VERSIONS = "~> 0.11"

      # What to do about it where Mertz is only a library.
      ADD_GEM = T.let(
        "Hearing a recording takes the gem #{GEM}. Add this to your Gemfile: gem \"#{GEM}\". " \
          "Without a Gemfile, run: gem install #{GEM}",
        String
      )

      # One version of basic-pitch's model, and what it has to add up to.
      ADDRESS = "https://raw.githubusercontent.com/spotify/basic-pitch/v0.4.0/" \
        "basic_pitch/saved_models/icassp_2022/nmp.onnx"
      CHECKSUM = "2c3c1d144bfa61ad236e92e169c13535c880469a12a047d4e73451f2c059a0ec"

      # The first reads recordings, and the second fetches them from the web.
      PROGRAMS = T.let(%w[ffmpeg yt-dlp].freeze, T::Array[String])

      # Program that installs others => how to ask it.
      INSTALLERS = T.let(
        {
          "brew" => "brew install",
          "apt-get" => "sudo apt-get install",
          "dnf" => "sudo dnf install",
          "pacman" => "sudo pacman -S"
        }.freeze,
        T::Hash[String, String]
      )

      # install says whether it may install the gem.
      sig { params(model: String, install: T::Boolean).void }
      def initialize(model: Recognizer::MODEL, install: false)
        @model = model
        @install = install
      end

      # Gets everything ready to read a source. Only the first recording has to wait. A piano has a model of its own, so
      # it needs no other.
      sig { params(source: String, piano: T::Boolean).void }
      def prepare(source, piano: false)
        needed = source.match?(Recording::URL) ? PROGRAMS : PROGRAMS.first(1)
        missing = needed.reject { |name| Common::Programs.find(name) }
        raise Error, advice(missing) if missing.any?

        add_gem unless gem?
        add_model unless piano || model.here?
      end

      private

      sig { returns(T::Boolean) }
      def gem? = Gem::Specification.find_all_by_name(GEM).any?

      sig { void }
      def add_gem
        raise Error, ADD_GEM unless @install

        warn("The first recording takes longer. Installing #{GEM}, which hears the notes.")
        # The first gem command on the PATH may belong to another Ruby.
        arguments = ["-S", "gem", "install", GEM, "--version", VERSIONS]
        Common::Programs.run(Gem.ruby, arguments, purpose: "install #{GEM}")
        Gem.refresh
      end

      sig { returns(Download) }
      def model
        Download.new(name: "the basic-pitch model", address: ADDRESS, checksum: CHECKSUM, path: @model)
      end

      sig { void }
      def add_model
        warn("Downloading the basic-pitch model (230 KB) to #{@model}.")
        model.get
      end

      # Each system has its own way to install programs.
      sig { params(programs: T::Array[String]).returns(String) }
      def advice(programs)
        installer = INSTALLERS.keys.find { |name| Common::Programs.find(name) }
        command = installer ? INSTALLERS.fetch(installer) : "with your package manager, install"
        "Reading this takes #{programs.join(" and ")}. To get it: #{command} #{programs.join(" ")}"
      end
    end
  end
end
