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

      const :title, String
      const :samples, T::Array[Float]

      class << self
        extend T::Sig

        # Takes a sound or video file, a web address, or a YouTube video's id. Only
        # fetch what you're allowed to copy.
        sig { params(source: String, rate: Integer).returns(Recording) }
        def load(source, rate: RATE)
          return from_file(source, rate:) if File.file?(source)
          return download(source, rate:) if source.match?(URL)
          return download("https://www.youtube.com/watch?v=#{source}", rate:) if source.match?(VIDEO_ID)

          raise Error, "#{source}: no such file, and not a web address"
        end

        private

        sig { params(path: String, rate: Integer, title: String).returns(Recording) }
        def from_file(path, rate:, title: File.basename(path, ".*"))
          arguments = ["-loglevel", "error", "-i", path]
          arguments += ["-ac", "1", "-ar", rate.to_s, "-f", "f32le", "-"]
          sound = Common::Programs.run("ffmpeg", arguments, purpose: "read the recording")
          samples = T.cast(sound.unpack("e*"), T::Array[Float])
          raise Error, "#{path}: there is no sound in it" if samples.empty?

          new(title:, samples:)
        end

        sig { params(address: String, rate: Integer).returns(Recording) }
        def download(address, rate:)
          Dir.mktmpdir("mertz") do |folder|
            arguments = ["--no-playlist", "--quiet", "--format", "bestaudio/best"]
            arguments += ["--no-simulate", "--print", "title"]
            arguments += ["--output", File.join(folder, "sound.%(ext)s"), "--", address]
            title = Common::Programs.run("yt-dlp", arguments, purpose: "download the recording")
            from_file(
              T.must(Dir[File.join(folder, "sound.*")].first),
              rate:,
              title: title.force_encoding(Encoding::UTF_8).strip
            )
          end
        end
      end
    end
  end
end
