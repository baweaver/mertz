# typed: strict
# frozen_string_literal: true

module Mertz
  class CLI
    # What mertz does without a command: takes any music and writes guitar tab.
    class Make < Command
      extend T::Sig

      # Half as fast, twice as fast, and what triplets can make of a beat.
      TEMPO_CONFUSIONS = T.let([1 / 2r, 2r, 2 / 3r].freeze, T::Array[Rational])

      # What a file name shouldn't have in it.
      AWKWARD = T.let(%r{[/\\:*?"<>|\x00-\x1f]+}, Regexp)

      # name is the music itself.
      sig { override.params(name: String).returns(Answer) }
      def answer(name)
        Arranging::Export.check(@options.files)
        source = source_from(name)
        maker = maker_for(source)
        return levels(maker, source:) if @options.levels

        tab = maker.tab
        File.write(plan_path(source), maker.draft) if maker.draft
        Answer.new(
          lines: [*write(tab, source:), *remarks(tab, source:, maker:)],
          data: {title: source.title, difficulty: tab.difficulty, tab: tab.text}
        )
      end

      private

      # The music, or the part of it that was asked for.
      sig { params(name: String).returns(Source) }
      def source_from(name)
        source = Source.open(name, bpm: @options.bpm, meter: @options.meter)
        bpm, measures, key = @options.bpm, @options.measures, @options.key
        source = source.at_tempo(bpm) if bpm && !source.heard
        source = source.excerpt(measures) if measures
        key ? source.in_key(Key.parse(key)) : source
      end

      # A file for each level, such as song-guitar.pdf and song-guitar-easy.pdf.
      sig { params(maker: Maker, source: Source).returns(Answer) }
      def levels(maker, source:)
        tabs = maker.levels
        lines = tabs.flat_map { |name, tab|
          files(source).map do |path|
            path = path.sub(/(\.\w+)\z/, "-#{name}\\1") unless name == :main
            Arranging::Export.write(tab, path:)
            "Wrote #{path}. Difficulty #{tab.difficulty}, #{Arranging::Abrsm.name(tab)}."
          end
        }
        lines << "As written it would be #{maker.natural}." if maker.natural
        data = tabs.transform_values { |tab|
          {difficulty: tab.difficulty, abrsm: Arranging::Abrsm.estimate(tab).round(1)}
        }
        Answer.new(lines:, data: {title: source.title, levels: data})
      end

      sig { params(source: Source).returns(T::Array[String]) }
      def files(source) = @options.files.any? ? @options.files : ["#{stem(source)}-guitar.pdf"]

      sig { params(source: Source).returns(Maker) }
      def maker_for(source)
        path = plan_path(source)
        raise Error, "#{path}: no such file" if @options.plan && !File.file?(path)

        Maker.new(
          source,
          plan: (Arranging::Piano::Plan.load(path) if File.file?(path)),
          tuning: @options.tuning || Arranging::Converter::AUTO,
          transpose: @options.transpose,
          capo: @options.capo,
          pickup: @options.pickup,
          difficulty: @options.difficulty,
          highlights: @options.highlights,
          tune: @options.tune
        )
      end

      # What the files are called when nobody says.
      sig { params(source: Source).returns(String) }
      def stem(source) = source.title.gsub(AWKWARD, " ").squeeze(" ").strip

      sig { params(source: Source).returns(String) }
      def plan_path(source) = @options.plan || "#{stem(source)}-plan.yml"

      sig { params(tab: Arranging::Tab, source: Source).returns(T::Array[String]) }
      def write(tab, source:)
        files(source).map do |path|
          Arranging::Export.write(tab, path:)
          "Wrote #{path}. Difficulty #{tab.difficulty}."
        end
      end

      # What there is to know about this tab, and how to change it.
      sig { params(tab: Arranging::Tab, source: Source, maker: Maker).returns(T::Array[String]) }
      def remarks(tab, source:, maker:)
        path = plan_path(source)
        lost = tab.result.dropped.size
        [
          ("Followed #{path}." if File.file?(path) && !maker.draft),
          ("Arranged for guitar. To change how, edit #{path} and run this again." if maker.draft),
          ("Left out #{lost} notes that no hand can reach." if lost.positive?),
          ("Left out #{tab.shed} notes to make it easier." if tab.shed.positive?),
          (slower_hint(maker.slower) unless maker.easy_enough),
          highlight_hint(maker.highlights),
          stubborn_hint(maker.stubborn),
          ("As written it would be #{maker.natural}." if maker.natural && (maker.draft || tab.shed.positive?)),
          tempo_hint(source.guessed_bpm)
        ].compact
      end

      sig { params(highlights: T::Array[T::Range[Integer]]).returns(T.nilable(String)) }
      def highlight_hint(highlights)
        return if highlights.empty?

        places = highlights.map { |numbers| Arranging::Piano::Plan.place_of(numbers) }
        "Kept fuller, as the high point: measures #{places.join(", ")}."
      end

      sig { params(measures: T::Array[Integer]).returns(T.nilable(String)) }
      def stubborn_hint(measures)
        return if measures.empty?

        runs = measures.sort.slice_when { |one, following| following > one + 1 }
        places = runs.map { |run| run.minmax.uniq.join("-") }
        "Harder than the rest: measures #{places.join(", ")}."
      end

      sig { params(share: T.nilable(Float)).returns(String) }
      def slower_hint(share)
        as_easy = "That is as easy as it gets"
        return "#{as_easy}." unless share

        "#{as_easy} at full speed. At #{(share * 100).round}% of the tempo " \
          "it is as easy as you asked."
      end

      # The rhythm depends on the tempo, and these are the ones that are easy to confuse.
      sig { params(bpm: T.nilable(Float)).returns(T.nilable(String)) }
      def tempo_hint(bpm)
        return unless bpm

        others = TEMPO_CONFUSIONS.map { |ratio| (bpm * ratio).round }
        "Heard about #{bpm.round} beats a minute. If the rhythm is off, " \
          "try --bpm #{others.join(", ")}, or your own count."
      end
    end
  end
end
