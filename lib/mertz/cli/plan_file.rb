# typed: strict
# frozen_string_literal: true

module Mertz
  class CLI
    # The plan that lies next to a song, from the last time or from a person.
    #
    # A plan that Mertz drafted and nobody touched is no more than what it thought back then. It doesn't keep Mertz from
    # arranging the song in a better way now. One that was edited is what somebody wants.
    class PlanFile
      extend T::Sig

      # named is whether somebody asked for this very file, which is followed whatever is in it.
      T::Sig::WithoutRuntime.sig { params(path: String, source: Source, named: T::Boolean).void }
      def initialize(path, source:, named: false)
        @path = path
        @source = source
        @named = named
        @text = T.let((File.read(path) if File.file?(path)), T.nilable(String))
        @found = T.let((Arranging::Piano::Plan.load(path) if named || @text), T.nilable(Arranging::Piano::Plan))
        @drafted = T.let(!named && drafted?, T::Boolean)
      end

      T::Sig::WithoutRuntime.sig { returns(String) }
      attr_reader :path

      # The plan to go by, if there is one.
      T::Sig::WithoutRuntime.sig { returns(T.nilable(Arranging::Piano::Plan)) }
      def plan = (@found unless @drafted)

      # How hard a draft was to be. That was asked for, so it holds until something else is.
      T::Sig::WithoutRuntime.sig { returns(T.nilable(Arranging::Difficulty)) }
      def difficulty
        plan = @found
        return if plan.nil? || !@drafted

        plan.difficulty || (Arranging::FULL if sealed?)
      end

      # Writes a draft. asked has the options that went into it. Only a draft without any takes the place of an older one.
      # With another one than the difficulty it isn't sealed, since the next run wouldn't know what was asked for.
      T::Sig::WithoutRuntime.sig { params(draft: String, asked: T::Set[String]).void }
      def write(draft, asked:)
        return if @text && !(@drafted && asked.empty?)

        @written = T.let((asked - ["difficulty"]).empty? ? Arranging::Piano::Seal.on(draft) : draft, T.nilable(String))
        File.write(path, @written)
      end

      # What became of an older draft, if anything did. draft is the new one, or nil if the song was arranged without a plan.
      T::Sig::WithoutRuntime.sig { params(draft: T.nilable(String)).returns(T.nilable(String)) }
      def remark(draft:)
        return unless @drafted
        return if draft && (@written.nil? || fields(@written) == fields(@text.to_s))

        "Mertz drafted #{path}, and nobody had changed it, so the song was arranged anew. Edit the plan to go by it."
      end

      private

      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def sealed? = Arranging::Piano::Seal.whole?(@text.to_s)

      # Drafts from before there was a seal are drafted again and compared.
      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def drafted?
        text, plan = @text, @found
        return false unless text && plan
        return true if sealed?

        !text.match?(Arranging::Piano::Seal::PLACE) &&
          text.start_with?(FIRST_LINE) &&
          [@source.song, *printed, *without_pickup].any? { |song|
            Arranging::Piano::PlanDraft.new(song, title: @source.title).like?(plan)
          }
      rescue Error
        false
      end

      # The song without its repeats written out, as Mertz 0.4 read it.
      T::Sig::WithoutRuntime.sig { returns(T.nilable(Songs::Midi::Song)) }
      def printed = @source.score&.then { |score| Songs::FromScore.from(score) }

      # The song without a pickup that its file doesn't mention, which Mertz 0.4 didn't look for.
      T::Sig::WithoutRuntime.sig { returns(T.nilable(Songs::Midi::Song)) }
      def without_pickup = (@source.with_pickup(0.0).song if @source.found_pickup)

      T::Sig::WithoutRuntime.sig { params(text: String).returns(T.untyped) }
      def fields(text) = YAML.safe_load(text)

      FIRST_LINE = T.let(Arranging::Piano::PlanDraft::HEADER.lines.fetch(0), String)
      private_constant :FIRST_LINE
    end
  end
end
