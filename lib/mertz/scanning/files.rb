# typed: strict
# frozen_string_literal: true

module Mertz
  module Scanning
    # Gets the two models the first time. They are copista-28m by KobiMusic, under the Apache License 2.0, in a format
    # that Ruby can run.
    class Files
      extend T::Sig

      FOLDER = T.let(File.join(Dir.home, ".cache", "mertz", "copista"), String)

      ADDRESS = "https://github.com/baweaver/mertz/releases/download/copista-28m"

      # Both together.
      SIZE = "123 MB"
      FINDER = "finder.onnx"
      WEIGHER = "reader.onnx"

      CHECKSUMS = T.let(
        {
          FINDER => "3760bcbbb33c37f3b03a5b3ad59f3abc95ec1112e1c622041788c4b458f22e4d",
          WEIGHER => "c729edbc6388e455793eaa58dced90eeb29375856626c9e439bcffe00114d8b7"
        }.freeze,
        T::Hash[String, String]
      )

      # What to do about the gem where Mertz is only a library.
      ADD_GEM = "Reading printed music takes the gem #{Listening::Setup::GEM}. Add it to your Gemfile, or run: mertz setup"

      T::Sig::WithoutRuntime.sig { params(folder: String).void }
      def initialize(folder: FOLDER)
        @folder = folder
      end

      # Only the first page has to wait. install says whether it may install the gem that runs the models.
      T::Sig::WithoutRuntime.sig { params(install: T::Boolean).void }
      def prepare(install: false)
        setup = Listening::Setup.new
        raise Error, ADD_GEM unless install || setup.gem?

        setup.add_gem unless setup.gem?
        return if here?

        warn("Downloading copista, which reads printed music (#{SIZE}), to #{@folder}.")
        get
      end

      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def here? = missing.empty?

      # Those that are whole already stay.
      T::Sig::WithoutRuntime.sig { void }
      def get = missing.each(&:get)

      # A model that is ready to run.
      T::Sig::WithoutRuntime.sig { params(name: String).returns(T.untyped) }
      def model(name)
        unless File.file?(path(name))
          raise Error, "Reading printed music takes two models (#{SIZE}). To get them: mertz setup"
        end

        require "onnxruntime"

        OnnxRuntime::InferenceSession.new(path(name))
      rescue LoadError
        raise Error, ADD_GEM
      end

      private

      T::Sig::WithoutRuntime.sig { returns(T::Array[Listening::Download]) }
      def missing = downloads.reject(&:here?)

      T::Sig::WithoutRuntime.sig { returns(T::Array[Listening::Download]) }
      def downloads
        CHECKSUMS.map do |name, checksum|
          Listening::Download.new(name:, address: "#{ADDRESS}/#{name}", checksum:, path: path(name))
        end
      end

      T::Sig::WithoutRuntime.sig { params(name: String).returns(String) }
      def path(name) = File.join(@folder, name)
    end
  end
end
