# typed: strict
# frozen_string_literal: true

require "tmpdir"

module Mertz
  module Listening
    # The sound of a recording as one channel of samples between -1 and 1.
    class Recording < T::Struct
      extend T::Sig

      # Samples a second, which is what the recognizer was trained on.
      RATE = 22_050

      URL = T.let(%r{\Ahttps?://}, Regexp)

      # YouTube's own name for a video, such as 6bj4Zb46fY8.
      VIDEO_ID = T.let(/\A[\w-]{11}\z/, Regexp)

      # Between -1 and 1. If nothing in a file is louder than this, it is silence or noise. The recognizer would hear
      # notes even in that.
      SILENCE = 0.001

      # A mix this quiet may be of two channels that cancel each other out. It is if one of them is so many times as loud.
      QUIET = 0.05
      LOUDER = 10

      # The first channel by itself, for FFmpeg.
      FIRST_CHANNEL = T.let(["-af", "pan=mono|c0=c0"].freeze, T::Array[String])

      const :title, String
      const :samples, T::Array[Float]

      # Samples a second.
      const :rate, Integer, default: RATE

      # The same with half as many samples a second.
      T::Sig::WithoutRuntime.sig { returns(Recording) }
      def halved
        pairs = samples.each_slice(2).map { |pair| pair.sum(0.0) / pair.size }
        Recording.new(title:, samples: pairs, rate: rate / 2)
      end

      class << self
        extend T::Sig

        # Takes a sound or video file, a web address, or a YouTube video's id. Only
        # fetch what you're allowed to copy.
        T::Sig::WithoutRuntime.sig { params(source: String, rate: Integer).returns(Recording) }
        def load(source, rate: RATE)
          return from_file(source, rate:) if File.file?(source)
          return download(source, rate:) if source.match?(URL)
          return download("https://www.youtube.com/watch?v=#{source}", rate:) if source.match?(VIDEO_ID)

          raise Error, "#{source}: no such file, and not a web address"
        end

        private

        T::Sig::WithoutRuntime.sig { params(path: String, rate: Integer, title: String).returns(Recording) }
        def from_file(path, rate:, title: File.basename(path, ".*"))
          samples = mixed(path, rate:)
          raise Error, "#{path}: there is no sound in it" if peak(samples) < SILENCE

          new(title:, samples:, rate:)
        end

        # Both channels together, or the first one if together they are nearly silent.
        T::Sig::WithoutRuntime.sig { params(path: String, rate: Integer).returns(T::Array[Float]) }
        def mixed(path, rate:)
          mix = decoded(path, rate:)
          return mix if peak(mix) >= QUIET

          first = decoded(path, rate:, filter: FIRST_CHANNEL)
          peak(first) > LOUDER * peak(mix) ? first : mix
        end

        # Without "file:", FFmpeg takes what is before a colon in a name for a protocol.
        T::Sig::WithoutRuntime.sig {
          params(path: String, rate: Integer, filter: T::Array[String]).returns(T::Array[Float])
        }
        def decoded(path, rate:, filter: [])
          arguments = ["-loglevel", "error", "-i", "file:#{path}", *filter]
          arguments += ["-ac", "1", "-ar", rate.to_s, "-f", "f32le", "-"]
          sound = Common::Programs.run("ffmpeg", arguments, purpose: "read the recording")
          T.cast(sound.unpack("e*"), T::Array[Float])
        end

        T::Sig::WithoutRuntime.sig { params(samples: T::Array[Float]).returns(Float) }
        def peak(samples) = samples.minmax.compact.map(&:abs).max || 0.0

        # The user's own settings for yt-dlp may leave other files beside the sound, or print more, so it says last where
        # the sound went. The settings count, since a site may want what is in them.
        T::Sig::WithoutRuntime.sig { params(address: String, rate: Integer).returns(Recording) }
        def download(address, rate:)
          Dir.mktmpdir("mertz") do |folder|
            arguments = ["--no-playlist", "--quiet", "--format", "bestaudio/best"]
            arguments += ["--no-simulate", "--print", "title", "--print", "after_move:filepath"]
            arguments += ["--output", File.join(folder, "sound.%(ext)s"), "--", address]
            said = Common::Programs.run("yt-dlp", arguments, purpose: "download the recording")
            title, path = said.force_encoding(Encoding::UTF_8).lines(chomp: true).last(2)
            raise Error, "yt-dlp found nothing at #{address}" unless title && path

            from_file(path, rate:, title: title.strip)
          end
        end
      end
    end
  end
end
