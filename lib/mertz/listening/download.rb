# typed: strict
# frozen_string_literal: true

require "digest"
require "fileutils"
require "net/http"
require "openssl"

module Mertz
  module Listening
    # A file that Mertz gets from the web the first time it needs it. It has to add up to what it did when Mertz was
    # tried with it, so half a file or a damaged one is never used.
    class Download < T::Struct
      extend T::Sig

      # A download may be somewhere else, and that somewhere else again.
      REDIRECTS = 5

      # What goes wrong between here and there. A company may look into every connection with a certificate of its own,
      # and a server may hang up.
      TROUBLE = T.let(
        [
          SystemCallError,
          SocketError,
          Timeout::Error,
          IOError,
          OpenSSL::SSL::SSLError,
          Net::ProtocolError,
          Net::HTTPBadResponse
        ].freeze,
        T::Array[T.class_of(StandardError)]
      )

      # What to call it in a message.
      const :name, String
      const :address, String
      const :checksum, String

      # Where it goes.
      const :path, String

      # Whether the whole file is there.
      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def here? = File.file?(path) && Digest::SHA256.file(path).hexdigest == checksum

      T::Sig::WithoutRuntime.sig { void }
      def get
        data = body(URI(address), left: REDIRECTS)
        raise Error, "The download of #{name} arrived damaged. Try again." if Digest::SHA256.hexdigest(data) != checksum

        save(data)
      end

      private

      # Under another name until all of it is there, so that nobody finds half a file.
      T::Sig::WithoutRuntime.sig { params(data: String).void }
      def save(data)
        FileUtils.mkdir_p(File.dirname(path))
        part = "#{path}.#{Process.pid}.part"
        File.binwrite(part, data)
        File.rename(part, path)
      rescue SystemCallError => e
        raise Error, "Could not save #{name}: #{e.message}"
      ensure
        FileUtils.rm_f(part) if part
      end

      T::Sig::WithoutRuntime.sig { params(from: URI::Generic, left: Integer).returns(String) }
      def body(from, left:)
        response = answer(from)
        return response.body.to_s if response.is_a?(Net::HTTPSuccess)

        target = response["location"]
        raise Error, "Could not download #{name}: #{response.message}" if target.nil? || left.zero?

        body(URI.join(from.to_s, target), left: left - 1)
      end

      T::Sig::WithoutRuntime.sig { params(from: URI::Generic).returns(Net::HTTPResponse) }
      def answer(from)
        Net::HTTP.get_response(from)
      rescue *TROUBLE => e
        raise Error, "Could not download #{name}: #{e.message}"
      end
    end
  end
end
