# typed: strict
# frozen_string_literal: true

require "digest"
require "fileutils"
require "net/http"

module Mertz
  module Listening
    # Gets what listening needs and Mertz can't include: a gem, a model and two programs.
    # It gets the first two by itself the first time, and says how to install the others.
    class Setup
      extend T::Sig

      GEM = "onnxruntime"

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

      sig { params(model: String).void }
      def initialize(model: Recognizer::MODEL)
        @model = model
      end

      # Gets everything ready to read a source. Only the first recording has to wait.
      sig { params(source: String).void }
      def prepare(source)
        needed = source.match?(Recording::URL) ? PROGRAMS : PROGRAMS.first(1)
        missing = needed.reject { |name| Common::Programs.find(name) }
        raise Error, advice(missing) if missing.any?

        add_gem unless gem?
        add_model unless File.file?(@model)
      end

      private

      sig { returns(T::Boolean) }
      def gem? = Gem::Specification.find_all_by_name(GEM).any?

      sig { void }
      def add_gem
        warn("The first recording takes longer. Installing #{GEM}, which hears the notes.")
        Common::Programs.run("gem", ["install", GEM], purpose: "install #{GEM}")
        Gem.refresh
      end

      sig { void }
      def add_model
        warn("Downloading the basic-pitch model (230 KB) to #{@model}.")
        data = download
        raise Error, "The basic-pitch model arrived damaged. Try again." if damaged?(data)

        FileUtils.mkdir_p(File.dirname(@model))
        File.binwrite(@model, data)
      end

      sig { returns(String) }
      def download
        response = Net::HTTP.get_response(URI(ADDRESS))
        return response.body.to_s if response.is_a?(Net::HTTPSuccess)

        raise Error, "Could not download the basic-pitch model: #{response.message}"
      rescue SystemCallError, SocketError, Timeout::Error => e
        raise Error, "Could not download the basic-pitch model: #{e.message}"
      end

      sig { params(data: String).returns(T::Boolean) }
      def damaged?(data) = Digest::SHA256.hexdigest(data) != CHECKSUM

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
