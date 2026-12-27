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
        Tabs::Export.check(@options.files)
        source = source_from(name)
        maker = maker_for(source)
        several = several_from(maker, source:)
        return several if several

        tab = maker.tab
        File.write(plan_path(source), maker.draft) if maker.draft
        said = said_about(tab, source:, maker:)
        Answer.new(
          lines: [*write(tab, source:), *said],
          data: {title: source.title, difficulty: tab.difficulty, tab: tab.text}
        )
      end

      private

      # What to know about a tab, and what else was asked.
      sig { params(tab: Tabs::Tab, source: Source, maker: Maker).returns(T::Array[String]) }
      def said_about(tab, source:, maker:)
        [
          *remarks(tab, source:, maker:),
          *insights_for({"" => tab}),
          *(odd_places(tab, source:) if @options.odd)
        ]
      end

      # The music, or the part of it that was asked for.
      sig { params(name: String).returns(Source) }
      def source_from(name)
        source = Source.open(
          name,
          bpm: @options.bpm,
          meter: @options.meter,
          sections: @options.sections,
          beside: @options.beside,
          piano: @options.piano
        )
        bpm, measures, key = @options.bpm, @options.measures, @options.key
        source = source.at_tempo(bpm) if bpm && !source.heard
        source = source.excerpt(measures) if measures
        key ? source.in_key(Theory::Key.parse(key)) : source
      end

      # What was asked for if that is more than one tab.
      sig { params(maker: Maker, source: Source).returns(T.nilable(Answer)) }
      def several_from(maker, source:)
        if @options.levels
          named = maker.levels.transform_keys { |name| name == :main ? "" : "-#{name}" }
          each_tab(named, source:, maker:)
        elsif @options.practice
          tab = maker.tab
          each_tab({"" => tab, "-practice" => Teaching::Practice.new(tab).call}, source:, maker:)
        elsif @options.duet
          duet(maker.duet, source:, maker:)
        elsif @options.segments
          parts = maker.segments
          raise Error, "No eight measures in a row are easy enough. Try --levels." if parts.empty?

          named = parts.transform_keys { |numbers| "-measures-#{numbers.minmax.join("-")}" }
          each_tab(named, source:, maker:)
        end
      end

      # A file for each, such as song-guitar.pdf and song-guitar-easy.pdf. named is what to
      # add to the name of the file.
      sig do
        params(named: T::Hash[String, Tabs::Tab], source: Source, maker: Maker)
          .returns(Answer)
      end
      def each_tab(named, source:, maker:)
        lines = named.flat_map { |suffix, tab|
          files(source).map { |path| write_as(tab, path: with_suffix(path, suffix:)) }
        }
        lines << "As written it would be #{maker.natural}." if maker.natural
        data = named.map { |suffix, tab|
          {name: suffix.delete_prefix("-"), difficulty: tab.difficulty, abrsm: Grading::Abrsm.estimate(tab).round(1)}
        }
        Answer.new(lines: lines + insights_for(named), data: {title: source.title, tabs: data})
      end

      # A tab for each guitar, and one recording of both.
      sig do
        params(tabs: T::Array[Tabs::Tab], source: Source, maker: Maker).returns(Answer)
      end
      def duet(tabs, source:, maker:)
        heard, seen = files(source).partition { |path|
          Tabs::Export::SOUNDS.include?(Tabs::Export.kind_of(path))
        }
        lines = tabs.each_with_index.flat_map { |tab, index|
          seen.map { |path| write_as(tab, path: with_suffix(path, suffix: "-#{index + 1}")) }
        }
        heard.each do |path|
          Tabs::Export.write(T.must(tabs.first), path:, others: tabs.drop(1))
          lines << "Wrote #{path}, both guitars together."
        end

        named = tabs.each.with_index(1).to_h { |tab, number| ["-guitar-#{number}", tab] }
        Answer.new(lines: lines + insights_for(named), data: {title: source.title, tabs: tabs.map(&:difficulty)})
      end

      sig { params(path: String, suffix: String).returns(String) }
      def with_suffix(path, suffix:) = path.sub(/(\.\w+)\z/, "#{suffix}\\1")

      sig { params(tab: Tabs::Tab, path: String).returns(String) }
      def write_as(tab, path:)
        Tabs::Export.write(tab, path:)
        said = "Wrote #{path}. Difficulty #{tab.difficulty} to play, #{Grading::Abrsm.name(tab)} as a whole."
        [said, Grading::Spikes.of(tab).to_s_or_nil].compact.join(" ")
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
          tune: @options.tune,
          tremolo: @options.tremolo,
          harmonics: @options.harmonics
        )
      end

      # What the files are called when nobody says.
      sig { params(source: Source).returns(String) }
      def stem(source) = source.title.gsub(AWKWARD, " ").squeeze(" ").strip

      sig { params(source: Source).returns(String) }
      def plan_path(source) = @options.plan || "#{stem(source)}-plan.yml"

      sig { params(tab: Tabs::Tab, source: Source).returns(T::Array[String]) }
      def write(tab, source:)
        files(source).map do |path|
          Tabs::Export.write(tab, path:)
          "Wrote #{path}. Difficulty #{tab.difficulty}."
        end
      end

      # Where it sounds like a mistake, and how much of a recording it carries.
      sig { params(tab: Tabs::Tab, source: Source).returns(T::Array[String]) }
      def odd_places(tab, source:)
        reading = source.reading
        witness = Listening::Checking::Witness.for(reading, tab:) if reading
        odd = Judging::Oddities.in(tab, witness:)
        likeness = Listening::Checking::Likeness.of(tab, reading:) if reading
        [
          "",
          odd.empty? ? "Nothing sounds odd." : "#{odd.size} places sound odd. Not every one is a mistake.",
          *odd.map(&:to_s),
          *musicality(tab, source:),
          ("It carries #{likeness} of 100 of the recording." if likeness),
          ("Signal to noise: #{Listening::Checking::Noise.new(tab, reading:)}." if reading),
          *(Listening::Checking::Contrast.new(tab, reading:).call if reading)
        ].compact
      end

      # The score, and what each question gave and whose it is.
      sig { params(tab: Tabs::Tab, source: Source).returns(T::Array[String]) }
      def musicality(tab, source:)
        found = Judging::Musicality.of(tab)
        questions = found.by_question.map { |name, score|
          format("  %3d  %s", score, Judging::Heuristics.credits.fetch(name))
        }
        steady = (100 * Voices::Steadiness.new(source.song, tab).score).round
        [
          "Musicality: #{found} of 100. By question, those that count most first:",
          *questions,
          "Notes in the octave of those around them: #{steady} of 100."
        ]
      end

      # For the main tab, or for each if they are all as important, such as the parts of a duet.
      sig { params(named: T::Hash[String, Tabs::Tab]).returns(T::Array[String]) }
      def insights_for(named)
        return [] unless @options.insights

        chosen = named.key?("") ? named.slice("") : named
        chosen.flat_map { |suffix, tab|
          insights(tab, name: suffix.empty? ? "it" : suffix.delete_prefix("-").sub("-", " "))
        }
      end

      # The techniques that it needs, what to know about the music, and what to do first.
      sig { params(tab: Tabs::Tab, name: String).returns(T::Array[String]) }
      def insights(tab, name:)
        techniques = Teaching::Insights.techniques(tab).map { |one|
          places = one.places.map { |numbers| numbers.minmax.uniq.join("-") }.join(", ")
          pattern = " (#{one.pattern})" if one.pattern
          "- #{one.name}#{pattern}, measures #{places}. #{one.practice}"
        }
        [
          "",
          "To play #{name} well:",
          *techniques,
          *Teaching::Insights.ideas(tab).map { |idea| "- #{idea}" },
          "",
          "What to do first:",
          *Teaching::Insights.plan(tab).each.with_index(1).map { |step, number| "#{number}. #{step}" }
        ]
      end

      # What there is to know about this tab, and how to change it.
      sig { params(tab: Tabs::Tab, source: Source, maker: Maker).returns(T::Array[String]) }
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
          Grading::Spikes.of(tab).to_s_or_nil,
          high_hint(tab),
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

      # Going past the twelfth fret is worth knowing about before you start.
      sig { params(tab: Tabs::Tab).returns(T.nilable(String)) }
      def high_hint(tab)
        high = tab.steps.select { |step| (step.shape.frets.max || 0) > Grading::Abrsm::HIGHEST }
        return if high.empty?

        measures = high.map { |step| tab.measure_at(step.tick).number }.uniq
        highest = high.flat_map { |step| step.shape.frets }.max
        "It goes up to fret #{highest}, in #{measures.size} of #{tab.measures.size} measures."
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
