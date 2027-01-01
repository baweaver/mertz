# typed: strict
# frozen_string_literal: true

module Mertz
  class CLI
    # The command that gets everything that Mertz can use and doesn't come with it.
    class Preparing < Command
      extend T::Sig

      # Said first, so that nobody thinks they need all of this.
      OPTIONAL = "Tabs from MIDI files and scores need none of this. It is for recordings, printed music and MP3 files."

      # Where the programs are from, for a system without an installer that Mertz knows.
      PAGES = T.let(
        {
          "ffmpeg" => "https://ffmpeg.org",
          "yt-dlp" => "https://github.com/yt-dlp/yt-dlp",
          "pdftoppm" => "https://poppler.freedesktop.org"
        }.freeze,
        T::Hash[String, String]
      )

      YES = T.let(/\Ay(es)?\z/i, Regexp)

      # One thing that Mertz can use.
      class Need < T::Struct
        const :name, String

        # What it does, and what there is none of without it.
        const :use, String
        const :without, String

        const :here, T.proc.returns(T::Boolean)

        # What to say before Mertz gets it, and how it does. A program has neither, since the system installs it.
        const :notice, T.nilable(String)
        const :get, T.nilable(T.proc.void)
      end

      # Nil if the command isn't this one.
      T::Sig::WithoutRuntime.sig { override.params(command: String).returns(T.nilable(Answer)) }
      def answer(command)
        return unless command == "setup"

        list
        get_missing unless @options.check || missing.empty?
        Answer.new(lines: ending, data: needs.map { |need| describe_need(need) }, status: missing.empty? ? 0 : 1)
      end

      private

      T::Sig::WithoutRuntime.sig { returns(T::Array[Need]) }
      def needs = @needs ||= T.let([*programs, *downloads], T.nilable(T::Array[Need]))

      T::Sig::WithoutRuntime.sig { returns(T::Array[Need]) }
      def programs
        recordings = "recordings#{" or MP3 files" unless Tabs::Export.mp3?}"
        [
          program("ffmpeg", use: "reads recordings and videos, and writes MP3 files", without: recordings),
          program("yt-dlp", use: "gets recordings from the web", without: "recordings from the web"),
          program("pdftoppm", use: "turns the pages of a PDF into pictures", without: "printed music from a PDF")
        ]
      end

      T::Sig::WithoutRuntime.sig { params(name: String, use: String, without: String).returns(Need) }
      def program(name, use:, without:)
        Need.new(name:, use:, without:, here: -> { !Common::Programs.find(name).nil? })
      end

      T::Sig::WithoutRuntime.sig { returns(T::Array[Need]) }
      def downloads
        setup = Listening::Setup.new
        [library(setup), model(setup), piano(Listening::Piano::Files.new), print(Scanning::Files.new)]
      end

      T::Sig::WithoutRuntime.sig { params(setup: Listening::Setup).returns(Need) }
      def library(setup)
        Need.new(
          name: Listening::Setup::GEM,
          use: "runs the models below",
          without: "recordings or printed music",
          here: -> { setup.gem? },
          notice: "Installing the gem #{Listening::Setup::GEM} (up to #{Listening::Setup::GEM_SIZE})",
          get: -> { setup.add_gem }
        )
      end

      T::Sig::WithoutRuntime.sig { params(setup: Listening::Setup).returns(Need) }
      def model(setup)
        Need.new(
          name: "basic-pitch",
          use: "hears the notes of any instrument",
          without: "recordings, other than with --piano",
          here: -> { setup.model? },
          notice: "Downloading basic-pitch (#{Listening::Setup::MODEL_SIZE})",
          get: -> { setup.add_model }
        )
      end

      T::Sig::WithoutRuntime.sig { params(files: Listening::Piano::Files).returns(Need) }
      def piano(files)
        Need.new(
          name: "Transkun",
          use: "hears a piano better, and often a guitar too",
          without: "--piano",
          here: -> { files.here? },
          notice: "Downloading Transkun (#{Listening::Piano::Files::SIZE})",
          get: -> { files.get }
        )
      end

      T::Sig::WithoutRuntime.sig { params(files: Scanning::Files).returns(Need) }
      def print(files)
        Need.new(
          name: "copista",
          use: "reads printed music from pictures and PDFs",
          without: "printed music",
          here: -> { files.here? },
          notice: "Downloading copista (#{Scanning::Files::SIZE})",
          get: -> { files.get }
        )
      end

      T::Sig::WithoutRuntime.sig { returns(T::Array[Need]) }
      def missing = needs.reject { |need| need.here.call }

      # What it says on the way. With --json, only the answer goes to standard output.
      T::Sig::WithoutRuntime.sig { params(line: String).void }
      def say(line = "")
        stream = @options.json ? $stderr : $stdout
        stream.puts(line)
        # Before the next program prints anything.
        stream.flush
      end

      T::Sig::WithoutRuntime.sig { void }
      def list
        say(OPTIONAL)
        say
        width = needs.map { |need| need.name.size }.max
        needs.each do |need|
          say("  #{need.name.ljust(T.must(width))}  #{need.here.call ? "there  " : "missing"}  #{need.use}")
        end

        say
      end

      # The programs come first, since they may need an answer, and the rest can go on alone.
      T::Sig::WithoutRuntime.sig { void }
      def get_missing
        programs, downloads = missing.partition { |need| need.get.nil? }
        install(programs.map(&:name)) if programs.any?
        downloads.each { |need| download(need) }
        say
      end

      T::Sig::WithoutRuntime.sig { params(names: T::Array[String]).void }
      def install(names)
        installer = Common::Installer.here
        return unless installer

        say("To install #{names.join(" and ")}:")
        names.each { |name| say("  #{installer.command(name).join(" ")}") }
        return unless agreed?

        # One by one, so that a system without one of them still gets the other.
        names.each { |name| say("Could not install #{name}.") unless installer.install(name) }
      end

      # Whether to run the commands above. Only a person can say so, or --yes.
      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def agreed?
        return true if @options.yes
        return false unless $stdin.tty?

        say("Run this now? [y/N]")
        $stdin.gets.to_s.strip.match?(YES)
      end

      T::Sig::WithoutRuntime.sig { params(need: Need).void }
      def download(need)
        say("#{need.notice}.")
        need.get&.call
      rescue Error => e
        say(e.message)
      end

      T::Sig::WithoutRuntime.sig { returns(T::Array[String]) }
      def ending
        return ["Everything is there."] if missing.empty?

        [
          "Missing:",
          *missing.map { |need| "  #{need.name}: without it, no #{need.without}. #{advice(need)}" }
        ]
      end

      # How to get what is missing.
      T::Sig::WithoutRuntime.sig { params(need: Need).returns(String) }
      def advice(need)
        return "To get it: mertz setup" if @options.check
        return "To try again: mertz setup" if need.get

        installer = Common::Installer.here
        installer ? "To get it: #{installer.command(need.name).join(" ")}" : "Get it from #{PAGES.fetch(need.name)}"
      end

      T::Sig::WithoutRuntime.sig { params(need: Need).returns(T::Hash[Symbol, T.untyped]) }
      def describe_need(need) = {name: need.name, use: need.use, here: need.here.call}
    end
  end
end
