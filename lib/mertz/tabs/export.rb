# typed: strict
# frozen_string_literal: true

require "tempfile"

module Mertz
  module Tabs
    # Writes a tab to a file. The extension decides what kind.
    module Export
      extend T::Sig
      include Kernel

      # Those that hold sound, where several guitars can be heard at once.
      SOUNDS = T.let(%w[.wav .mp3].freeze, T::Array[String])

      KINDS = T.let(%w[.txt .pdf .musicxml .mid .wav .mp3 .json].freeze, T::Array[String])

      # In thousands of bits a second.
      BITRATE = "64"

      module_function

      # others play along in a recording.
      T::Sig::WithoutRuntime.sig { params(tab: Tab, path: String, others: T::Array[Tab]).void }
      def write(tab, path:, others: [])
        check([path])
        File.binwrite(path, contents(tab, kind: kind_of(path), others:))
      end

      # Raises before any slow work starts if a file couldn't be written.
      T::Sig::WithoutRuntime.sig { params(paths: T::Array[String]).void }
      def check(paths)
        paths.each do |path|
          unless KINDS.include?(kind_of(path))
            raise Error, "Can't write #{path}: use one of #{KINDS.join(" ")}"
          end

          if kind_of(path) == ".mp3" && !mp3?
            raise Error, "MP3 needs the program lame or ffmpeg. To get one: mertz setup. Or write .wav instead."
          end

          check_place(path)
        end
      end

      # Raises if there can't be a file of this name.
      T::Sig::WithoutRuntime.sig { params(path: String).void }
      def check_place(path)
        folder = File.dirname(path)
        raise Error, "Can't write #{path}: there is no folder #{folder}" unless File.directory?(folder)
        raise Error, "Can't write #{path}: it is a folder" if File.directory?(path)
        return if File.writable?(File.exist?(path) ? path : folder)

        raise Error, "Can't write #{path}: you may not write there"
      end

      # Whether there is a program here that makes MP3 files.
      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def mp3? = !(Common::Programs.find("lame") || Common::Programs.find("ffmpeg")).nil?

      T::Sig::WithoutRuntime.sig { params(path: String).returns(String) }
      def kind_of(path) = File.extname(path).downcase

      T::Sig::WithoutRuntime.sig { params(tab: Tab, kind: String, others: T::Array[Tab]).returns(String) }
      def contents(tab, kind:, others: [])
        case kind
        when ".txt"
          tab.text
        when ".pdf"
          Page.new(tab).to_pdf
        when ".mid"
          tab.midi
        when ".wav"
          Synth.new(tab, others:).to_wav
        when ".mp3"
          mp3(Synth.new(tab, others:).to_wav)
        else
          kind == ".json" ? Data.new(tab).to_s : tab.musicxml
        end
      end

      # Ruby has no MP3 encoder, so another program does it.
      T::Sig::WithoutRuntime.sig { params(wav: String).returns(String) }
      def mp3(wav)
        Tempfile.create(["mertz", ".wav"], binmode: true) do |source|
          source.write(wav)
          source.flush
          name = Common::Programs.find("lame") ? "lame" : "ffmpeg"
          Common::Programs.run(name, mp3_arguments(name, source.path), purpose: "make the MP3")
        end
      end

      T::Sig::WithoutRuntime.sig { params(name: String, wav_path: String).returns(T::Array[String]) }
      def mp3_arguments(name, wav_path)
        return ["--quiet", "-m", "m", "-b", BITRATE, wav_path, "-"] if name == "lame"

        ["-loglevel", "error", "-i", wav_path, "-b:a", "#{BITRATE}k", "-f", "mp3", "-"]
      end
    end
  end
end
