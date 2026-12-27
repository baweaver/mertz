# typed: strict
# frozen_string_literal: true

require "digest"
require "fileutils"
require "net/http"

module Mertz
  module Listening
    class Piano
      # Gets the files of the model the first time. Each has to add up to what it did when Mertz was tried with it.
      class Files
        extend T::Sig

        ADDRESS = "https://huggingface.co/TuesdayCrowd/transkun-onnx/resolve/main"
        CHECKSUMS = T.let(
          {
            "transkun.onnx" => "6d6960ecbce5c3d51051ebc1ebdeec4d3018ea6cfd360fb1ae96359aa7a075a3",
            "transkun-heads.onnx" => "f609f53fbb4df0a2165f941aff1d5a1c1063ba40aaa699365448dca5d9f3544d",
            "freq2mels.f32" => "449f2a5269cde41f6705cfde7157240ce7c8930f20b50909d57e633395bbf0f4",
            "windows.f32" => "b059ebf1e5550a8186b120ddf3f068dd9075e72338051bcd0349c1f436ddb14f",
            "params.json" => "4d52da9e78782329be6119a68fe4f0a2f98561d2874782e2bb17426620aed065"
          }.freeze,
          T::Hash[String, String]
        )

        # A download may be somewhere else, and that somewhere else again.
        REDIRECTS = 5

        sig { params(folder: String).void }
        def initialize(folder: Piano::FOLDER)
          @folder = folder
        end

        sig { void }
        def prepare
          missing = CHECKSUMS.keys.reject { |name| File.file?(File.join(@folder, name)) }
          return if missing.empty?

          warn("Downloading Transkun, which hears pianos (59 MB), to #{@folder}.")
          FileUtils.mkdir_p(@folder)
          missing.each { |name| get(name) }
        end

        private

        sig { params(name: String).void }
        def get(name)
          data = body(URI("#{ADDRESS}/#{name}"), left: REDIRECTS)
          raise Error, "#{name} arrived damaged. Try again." if Digest::SHA256.hexdigest(data) != CHECKSUMS.fetch(name)

          File.binwrite(File.join(@folder, name), data)
        rescue SystemCallError, SocketError, Timeout::Error => e
          raise Error, "Could not download #{name}: #{e.message}"
        end

        sig { params(address: URI::Generic, left: Integer).returns(String) }
        def body(address, left:)
          response = Net::HTTP.get_response(address)
          return response.body.to_s if response.is_a?(Net::HTTPSuccess)

          target = response["location"]
          raise Error, "Could not download #{address}: #{response.message}" if target.nil? || left.zero?

          body(URI.join(address.to_s, target), left: left - 1)
        end
      end
    end
  end
end
