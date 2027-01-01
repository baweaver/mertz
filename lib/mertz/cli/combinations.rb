# typed: strict
# frozen_string_literal: true

module Mertz
  class CLI
    # Which options go with a command, and with each other. An option that would do nothing is an error, so that
    # nobody thinks that it worked.
    class Combinations
      extend T::Sig

      BOARD = T.let(%w[tuning stretch].freeze, T::Array[String])

      # Command => the options that it uses, besides --json.
      COMMANDS = T.let(
        {
          "check" => %w[against pickup],
          "audit" => [],
          "compare" => %w[measures out],
          "chords" => %w[guitar],
          "keys" => %w[guitar limit],
          "fill" => %w[guitar chords voices rhythm out] + BOARD,
          "bass" => %w[guitar out] + BOARD,
          "parallels" => %w[guitar],
          "voicings" => %w[melody bass voices limit] + BOARD,
          "blend" => %w[key voices strategy style limit] + BOARD,
          "harmonize" => %w[key],
          "thin" => %w[voices] + BOARD,
          "scale" => [],
          "setup" => %w[yes check]
        }.freeze,
        T::Hash[String, T::Array[String]]
      )

      # What a tab of a song uses.
      SONG = T.let(
        %w[
          key
          tuning
          transpose
          capo
          pickup
          bpm
          meter
          measures
          pages
          score
          tune
          tremolo
          harmonics
          sections
          piano
          beside
          levels
          segments
          practice
          insights
          odd
          duet
          difficulty
          highlight
          plan
          out
        ]
          .freeze,
        T::Array[String]
      )

      # How many words come after a command that takes more or less than one. compare takes any number.
      WORDS = T.let(
        {"blend" => 2, "scale" => 2, "compare" => nil, "setup" => 0}.freeze,
        T::Hash[String, T.nilable(Integer)]
      )

      # Each of these makes other tabs than the usual one.
      VERSIONS = T.let(%w[levels segments practice duet].freeze, T::Array[String])

      # How to listen to a recording with more in it than one guitar at one speed.
      LISTENING = T.let(%w[sections piano beside].freeze, T::Array[String])

      # Two options of which one would do nothing.
      APART = T.let(
        [
          *VERSIONS.combination(2),
          *VERSIONS.product(%w[odd]),
          # Each of these has its own idea of how hard a tab should be.
          *%w[levels segments].product(%w[difficulty]),
          %w[segments highlight],
          # These find the tempo and the meter of each section.
          *LISTENING.product(%w[bpm meter no-piano]),
          %w[plan tune],
          %w[plan duet],
          %w[yes check],
          # Only music that is played as it is written can have a capo, and with one there are no harmonics.
          *[*LISTENING, "plan", "duet", "tremolo", "harmonics"].product(%w[capo])
        ].freeze,
        T::Array[T::Array[String]]
      )

      # What standard output has no room for next to a text tab.
      ALONE = T.let([*VERSIONS, "json"].freeze, T::Array[String])

      T::Sig::WithoutRuntime.sig { params(command: String, options: Options).void }
      def initialize(command, options:)
        @command = command
        @options = options
        @given = T.let(options.given, T::Set[String])
      end

      # Raises if an option or a word would do nothing. arguments come after the command.
      T::Sig::WithoutRuntime.sig { params(arguments: T::Array[String]).void }
      def check(arguments)
        useless = @given.find { |name| !used.include?(name) }
        raise Error, "--#{useless} does nothing #{purpose}. mertz help options says what it is for." if useless

        one, other = APART.find { |pair| pair.all? { |name| @options.names.include?(name) } }
        raise Error, "--#{one} and --#{other} don't go together" if one

        check_output
        check_words(arguments)
      end

      private

      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def song? = !COMMANDS.key?(@command)

      T::Sig::WithoutRuntime.sig { returns(T::Array[String]) }
      def used = [*COMMANDS.fetch(@command, SONG), "json"]

      T::Sig::WithoutRuntime.sig { returns(String) }
      def purpose = song? ? "for the tab of a song" : "with mertz #{@command}"

      T::Sig::WithoutRuntime.sig { void }
      def check_output
        return unless @options.files.include?(STANDARD)

        other = ALONE.find { |name| @given.include?(name) }
        raise Error, "-o #{STANDARD} and --#{other} don't go together" if other
      end

      T::Sig::WithoutRuntime.sig { params(arguments: T::Array[String]).void }
      def check_words(arguments)
        most = song? ? 0 : WORDS.fetch(@command, 1)
        return if most.nil? || arguments.size <= most

        extra = arguments.drop(most).join(" ")
        raise Error, "Mertz makes a tab of one song at a time, so run it again for #{extra}" if song?

        raise Error, "mertz #{@command} has no use for #{extra}. Put words that belong together in quotes."
      end
    end
  end
end
