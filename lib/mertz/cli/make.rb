# typed: strict
# frozen_string_literal: true

module Mertz
  class CLI
    # What mertz does without a command: takes any music and writes guitar tab.
    class Make < Command
      extend T::Sig

      # Half as fast, twice as fast, and what triplets can make of a beat.
      TEMPO_CONFUSIONS = T.let([1 / 2r, 2r, 2 / 3r].freeze, T::Array[Rational])

      # For music whose tune a plan would lose.
      FOUND_TUNE = "Arranged for guitar, around the tune that it found. To change how, try --tune top, --transpose or --tuning."

      # For music whose tune is on top of chords or quick figures, where only the highest notes carry it.
      TOP_TUNE = "Arranged for guitar, around its highest notes. To change how, try --tune found, --transpose or --tuning."

      # For an arrangement that has less in it than would fit on the strings.
      FULL_HINT = "For the full version, however hard it is, add --difficulty full."

      # For a plan that was written before there was a playable version.
      PLAYABLE_HINT = "For what hands can play, add --difficulty playable."

      # For what is written high, as guitar music is.
      LOWERED = "Read as guitar music, which sounds an octave lower than it is written. To leave it up there, add --transpose 0."

      # For music that somebody sings or plays over an accompaniment.
      SOLO_PART = "Arranged for guitar, around %s. To look for the tune in every part, try --tune found."

      # What a file name shouldn't have in it.
      AWKWARD = T.let(%r{[/\\:*?"<>|\x00-\x1f]+}, Regexp)

      # With these the plan from the last time stays out of it.
      WITHOUT_PLAN = T.let(Set["sections", "piano", "beside", "tune", "duet"].freeze, T::Set[String])

      # Options that a plan has in it afterwards.
      DECIDING = T.let(
        Set["tuning", "transpose", "pickup", "key", "bpm", "difficulty", "highlight"].freeze,
        T::Set[String]
      )

      # What each kind of music has no use for, and why.
      USELESS = T.let(
        {
          midi: [%w[meter beside no-piano], "a MIDI file"],
          score: [%w[meter beside sections piano no-piano], "a score"],
          print: [%w[meter beside sections piano no-piano], "printed music"]
        }.freeze,
        T::Hash[Symbol, [T::Array[String], String]]
      )

      # What only a page has.
      PAGE_OPTIONS = T.let(%w[pages score].freeze, T::Array[String])

      # The first bytes of what may come from standard input, and what to call it.
      BEGINNINGS = T.let(
        {"MThd" => ".mid", "PK" => ".mxl", "<" => ".musicxml", "\xEF\xBB\xBF<" => ".musicxml"}.freeze,
        T::Hash[String, String]
      )

      # name is the music itself.
      T::Sig::WithoutRuntime.sig { override.params(name: String).returns(Answer) }
      def answer(name)
        @name = T.let(name, T.nilable(String))
        check_files(@options.files)
        source = source_from(name)
        check_files(files(source))
        maker = maker_for(source)
        several = several_from(maker, source:)
        return several if several

        tab = maker.tab
        wrote = write(tab, source:)
        maker.draft&.then { |draft| plan_file(source)&.write(draft, asked: @options.given & DECIDING) }
        whole_answer(tab, source:, said: [*wrote, *remarks(tab, source:, maker:)])
      end

      private

      # Everything there is to say about one tab. Where the tab itself is printed, the rest goes beside it.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, source: Source, said: T::Array[String]).returns(Answer) }
      def whole_answer(tab, source:, said:)
        insights = insights_for({"" => tab})
        odd = @options.odd ? odd_places(tab, source:) : []
        said += insights + odd
        data = {title: source.title, **numbers(tab), tab: tab.text, **listed(insights:, odd:)}
        return Answer.new(lines: said, data:) unless @options.files.include?(STANDARD)

        $stderr.puts(said)
        Answer.new(lines: [tab.text], data:)
      end

      # How hard a tab is, and where the left hand has the most to do.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T::Hash[Symbol, T.untyped]) }
      def numbers(tab)
        {difficulty: tab.difficulty, abrsm: Grading::Abrsm.estimate(tab).round(1), **Tabs::Data.new(tab).haste}
      end

      # Lines for a program, without those that only make room, and without names that have nothing.
      T::Sig::WithoutRuntime.sig { params(lines: T::Array[String]).returns(T::Hash[Symbol, T::Array[String]]) }
      def listed(**lines) = lines.transform_values { |some| some.reject(&:empty?) }.reject { |_, some| some.empty? }

      # Raises if a file can't be written, or is what the tab is made from.
      T::Sig::WithoutRuntime.sig { params(paths: T::Array[String]).void }
      def check_files(paths)
        named = paths - [STANDARD]
        Tabs::Export.check(named)
        check_outputs(named, from: [@name, @options.beside].compact)
      end

      # The music, or the part of it that was asked for.
      T::Sig::WithoutRuntime.sig { params(name: String).returns(Source) }
      def source_from(name)
        source = name == STANDARD ? from_input : opened(name)
        measures, key = @options.measures, @options.key
        source = source.with_pickup(T.must(@options.pickup)) if pickup_first?(source)
        source = source.passage(measures) if measures
        key ? source.in_key(Theory::Key.parse(key)) : source
      end

      # Whether the pickup has to be set before the measures are counted. A score that is written out has one already.
      T::Sig::WithoutRuntime.sig { params(source: Source).returns(T::Boolean) }
      def pickup_first?(source) = !@options.pickup.nil? && !@options.measures.nil? && source.score.nil?

      # Whatever comes from standard input, which has no name to say what it is.
      T::Sig::WithoutRuntime.sig { returns(Source) }
      def from_input
        data = $stdin.binmode.read.to_s
        _, ending = BEGINNINGS.find { |beginning, _| data.start_with?(beginning.b) }
        Dir.mktmpdir("mertz") do |folder|
          path = File.join(folder, "song#{ending}")
          File.binwrite(path, data)
          opened(path)
        end
      end

      T::Sig::WithoutRuntime.sig { params(name: String).returns(Source) }
      def opened(name)
        kind = Source.kind_of(name)
        check_kind(name, kind:)
        ask_for_patience(name, kind:)
        Source.open(
          name,
          bpm: @options.bpm,
          meter: @options.meter,
          sections: @options.sections,
          beside: @options.beside,
          piano: @options.piano,
          install: true,
          pages: @options.pages,
          keep: @options.score
        )
      end

      # Raises if an option is for another kind of music.
      T::Sig::WithoutRuntime.sig { params(name: String, kind: Symbol).void }
      def check_kind(name, kind:)
        useless, what = USELESS[kind]
        option = useless&.find { |one| @options.names.include?(one) }
        raise Error, "--#{option} is for recordings, and #{name} is #{what}" if option

        page = PAGE_OPTIONS.find { |one| @options.names.include?(one) } unless kind == :print
        raise Error, "--#{page} is for printed music, such as a PDF" if page
      end

      # One line for somebody who watches, since nothing else is printed until the end.
      T::Sig::WithoutRuntime.sig { params(name: String, kind: Symbol).void }
      def ask_for_patience(name, kind:)
        return unless $stderr.tty?

        title = File.basename(name)
        $stderr.puts(
          if kind != :recording
            "Making a tab of #{title}. A long piece takes a minute, and a hard one a few."
          elsif @options.piano
            "Listening to #{title}. That takes about as long as the music."
          else
            "Listening to #{title}. That takes a minute, or about as long as the music for a piano or a guitar."
          end
        )
      end

      # What was asked for if that is more than one tab.
      T::Sig::WithoutRuntime.sig { params(maker: Maker, source: Source).returns(T.nilable(Answer)) }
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
      T::Sig::WithoutRuntime.sig do
        params(named: T::Hash[String, Tabs::Tab], source: Source, maker: Maker)
          .returns(Answer)
      end
      def each_tab(named, source:, maker:)
        lines = named.flat_map { |suffix, tab|
          files(source).map { |path| write_as(tab, path: with_suffix(path, suffix:)) }
        }
        lines << "As written it would be #{maker.natural}." if maker.natural
        insights = insights_for(named)
        data = named.map { |suffix, tab|
          {name: suffix.delete_prefix("-"), **numbers(tab)}
        }
        Answer.new(
          lines: [*lines, *found_out(source, maker:), *full_hint(maker), *insights],
          data: {title: source.title, tabs: data, **listed(insights:)}
        )
      end

      # A tab for each guitar, and one recording of both.
      T::Sig::WithoutRuntime.sig do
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
          check_files([path])
          Tabs::Export.write(T.must(tabs.first), path:, others: tabs.drop(1))
          lines << "Wrote #{path}, both guitars together."
        end

        named = tabs.each.with_index(1).to_h { |tab, number| ["-guitar-#{number}", tab] }
        insights = insights_for(named)
        data = {title: source.title, tabs: tabs.map(&:difficulty), **listed(insights:)}
        Answer.new(lines: [*lines, *found_out(source, maker:), *full_hint(maker), *insights], data:)
      end

      T::Sig::WithoutRuntime.sig { params(path: String, suffix: String).returns(String) }
      def with_suffix(path, suffix:) = path.sub(/(\.\w+)\z/, "#{suffix}\\1")

      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, path: String).returns(String) }
      def write_as(tab, path:)
        # With what was added to its name it may be the song after all.
        check_files([path])
        Tabs::Export.write(tab, path:)
        said = "Wrote #{path}. Difficulty #{tab.difficulty} to play, #{Grading::Abrsm.name(tab)} as a whole."
        [said, Grading::Spikes.of(tab).to_s_or_nil].compact.join(" ")
      end

      T::Sig::WithoutRuntime.sig { params(source: Source).returns(T::Array[String]) }
      def files(source)
        @options.files.any? ? @options.files : ["#{stem(source)}#{part}-guitar.pdf"]
      end

      # What to add to the name of a song if only a part of it was asked for, so that it doesn't write over the whole.
      T::Sig::WithoutRuntime.sig { returns(T.nilable(String)) }
      def part
        measures = @options.measures
        "-measures-#{Arranging::Piano::Plan.place_of(measures)}" if measures
      end

      # The plan to go by: the one that was asked for, or the one from the last time. What was heard section by
      # section has other tracks than the plan was made for, and a tune and a duet are arranged without one.
      T::Sig::WithoutRuntime.sig { params(source: Source).returns(T.nilable(Arranging::Piano::Plan)) }
      def plan_for(source) = plan_file(source)&.plan

      # The file that the plan is in, or will be.
      T::Sig::WithoutRuntime.sig { params(source: Source).returns(T.nilable(PlanFile)) }
      def plan_file(source)
        named = @options.plan
        path = plan_path(source)
        return if path.nil? || (named.nil? && @options.given.intersect?(WITHOUT_PLAN))

        @plan_file ||= T.let(PlanFile.new(path, source:, named: !named.nil?), T.nilable(PlanFile))
      end

      # Highlights are an exception to a ceiling, so there has to be one.
      T::Sig::WithoutRuntime.sig { params(source: Source).void }
      def check_highlights(source)
        return if @options.highlights.nil? || @options.levels

        plan = plan_for(source)
        limit = @options.difficulty || (plan ? plan.difficulty : Arranging::PLAYABLE)
        return unless limit.nil? || limit == Arranging::FULL

        raise(
          Error,
          "--highlight does nothing in a full version. Add --difficulty, which says how hard the rest may be."
        )
      end

      T::Sig::WithoutRuntime.sig { params(source: Source).returns(Maker) }
      def maker_for(source)
        check_highlights(source)
        Maker.new(
          source,
          plan: plan_for(source),
          tuning: @options.tuning || Arranging::Converter::AUTO,
          transpose: @options.transpose,
          capo: @options.capo,
          pickup: (@options.pickup unless pickup_first?(source)),
          bpm: @options.bpm,
          difficulty: @options.difficulty || plan_file(source)&.difficulty,
          highlights: @options.highlights,
          tune: @options.tune,
          tremolo: @options.tremolo,
          harmonics: @options.harmonics
        )
      end

      # What the files are called when nobody says.
      T::Sig::WithoutRuntime.sig { params(source: Source).returns(String) }
      def stem(source) = source.title.gsub(AWKWARD, " ").squeeze(" ").strip

      # A part of a song has a plan of its own. What comes from standard input has no name of its own, so its plan
      # would be taken for that of the next song.
      T::Sig::WithoutRuntime.sig { params(source: Source).returns(T.nilable(String)) }
      def plan_path(source)
        plan = @options.plan
        return plan if plan || @name == STANDARD

        "#{stem(source)}#{part}-plan.yml"
      end

      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, source: Source).returns(T::Array[String]) }
      def write(tab, source:)
        (files(source) - [STANDARD]).map do |path|
          Tabs::Export.write(tab, path:)
          "Wrote #{path}. Difficulty #{tab.difficulty}."
        end
      end

      # Where it sounds like a mistake, and how much of a recording it carries.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, source: Source).returns(T::Array[String]) }
      def odd_places(tab, source:)
        reading = source.reading
        witness = Listening::Checking::Witness.for(reading, tab:) if reading
        odd = Judging::Oddities.in(tab, witness:)
        likeness = Listening::Checking::Likeness.of(tab, reading:) if reading
        [
          "",
          how_many_odd(odd.size),
          *odd.map(&:to_s),
          *musicality(tab, source:),
          ("It carries #{likeness} of 100 of the recording." if likeness),
          ("Signal to noise: #{Listening::Checking::Noise.new(tab, reading:)}." if reading),
          *(Listening::Checking::Contrast.new(tab, reading:).call if reading)
        ].compact
      end

      T::Sig::WithoutRuntime.sig { params(number: Integer).returns(String) }
      def how_many_odd(number)
        return "Nothing sounds odd." if number.zero?
        return "1 place sounds odd. It may not be a mistake." if number == 1

        "#{number} places sound odd. Not every one is a mistake."
      end

      # The score, and what each question gave and whose it is.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, source: Source).returns(T::Array[String]) }
      def musicality(tab, source:)
        found = Judging::Musicality.of(tab)
        # Music that is played as written says nothing about which notes are the tune.
        return ["Musicality: can't say, because no tune is marked in it."] if found.answers.empty?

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
      T::Sig::WithoutRuntime.sig { params(named: T::Hash[String, Tabs::Tab]).returns(T::Array[String]) }
      def insights_for(named)
        return [] unless @options.insights

        chosen = named.key?("") ? named.slice("") : named
        chosen.flat_map { |suffix, tab|
          insights(tab, name: suffix.empty? ? "it" : suffix.delete_prefix("-").sub("-", " "))
        }
      end

      # The techniques that it needs, what to know about the music, and what to do first.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, name: String).returns(T::Array[String]) }
      def insights(tab, name:)
        steps = Teaching::Insights.plan(tab, practice: "--practice")
        [
          "",
          "To play #{name} well:",
          *techniques(tab),
          *Teaching::Insights.ideas(tab).map { |idea| "- #{idea}" },
          "",
          "What to do first:",
          *steps.each.with_index(1).map { |step, number| "#{number}. #{step}" }
        ]
      end

      # Each with where it is needed and how to practice it.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T::Array[String]) }
      def techniques(tab)
        Teaching::Insights.techniques(tab).map { |one|
          places = one.places.map { |numbers| numbers.minmax.uniq.join("-") }.join(", ")
          pattern = " (#{one.pattern})" if one.pattern
          "- #{one.name}#{pattern}, measures #{places}. #{one.practice}"
        }
      end

      # What there is to know about this tab, and how to change it.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, source: Source, maker: Maker).returns(T::Array[String]) }
      def remarks(tab, source:, maker:)
        lost, shed = tab.result.dropped.size, tab.shed
        [
          *found_out(source, maker:),
          *plan_hints(source, maker:),
          ("Left out #{counted(lost, "note")} that no hand can reach." if lost.positive?),
          easier_hint(shed, maker:),
          (slower_hint(maker.slower) unless maker.easy_enough),
          highlight_hint(maker.highlights),
          Grading::Spikes.of(tab).to_s_or_nil,
          high_hint(tab),
          busy_hint(tab),
          ("As written it would be #{maker.natural}." if maker.natural && (arranged?(maker) || shed.positive?)),
          tempo_hint(source.guessed_bpm)
        ].compact
      end

      # A line if there is more to have.
      T::Sig::WithoutRuntime.sig { params(maker: Maker).returns(T::Array[String]) }
      def full_hint(maker) = maker.fuller? ? [FULL_HINT] : []

      # What went, and how to have it back if nobody asked for less.
      T::Sig::WithoutRuntime.sig { params(shed: Integer, maker: Maker).returns(T.nilable(String)) }
      def easier_hint(shed, maker:)
        return ("Left out #{counted(shed, "note")} to make it easier." if shed.positive?) unless maker.fuller?

        what = shed.positive? ? "Left out #{counted(shed, "note")}" : "Moved notes"
        "#{what} so that hands can play it. #{FULL_HINT}"
      end

      # Whether it changed the music without being asked how.
      T::Sig::WithoutRuntime.sig { params(maker: Maker).returns(T::Boolean) }
      def arranged?(maker) = maker.found_tune? || !maker.draft.nil?

      # What it was arranged by, and what became of the plan from the last time.
      T::Sig::WithoutRuntime.sig { params(source: Source, maker: Maker).returns(T::Array[T.nilable(String)]) }
      def plan_hints(source, maker:)
        remark = plan_file(source)&.remark(draft: maker.draft)
        [*way_hints(source, maker:), ceiling_hint(source), remark]
      end

      # Which plan the tab goes by, or what else it was arranged by.
      T::Sig::WithoutRuntime.sig { params(source: Source, maker: Maker).returns(T::Array[T.nilable(String)]) }
      def way_hints(source, maker:)
        path = plan_path(source)
        return ["Followed #{path}."] if maker.follows_plan?
        return [format(SOLO_PART, maker.solo_part)] if maker.solo_part
        return [maker.top_tune? ? TOP_TUNE : FOUND_TUNE] if maker.found_tune?
        return [] unless maker.draft

        ["Arranged for guitar.#{" To change how, edit #{path} and run this again." if path}"]
      end

      # What Mertz found out about the music that the file doesn't say, and how to overrule it.
      T::Sig::WithoutRuntime.sig { params(source: Source, maker: Maker).returns(T::Array[String]) }
      def found_out(source, maker:)
        [
          source.repeats,
          *source.findings,
          pickup_hint(source, maker:),
          (LOWERED if maker.lowered?),
          refit_hint(maker.refitted)
        ].compact
      end

      # semitones is how far up it went, or nil if it stayed.
      T::Sig::WithoutRuntime.sig { params(semitones: T.nilable(Integer)).returns(T.nilable(String)) }
      def refit_hint(semitones)
        return unless semitones

        "Moved it #{semitones.positive? ? "up" : "down"} #{counted(semitones.abs, "semitone")}, since much of it doesn't fit " \
          "on the strings where it is written. To leave it there, add --transpose 0."
      end

      # A plan has its own pickup.
      T::Sig::WithoutRuntime.sig { params(source: Source, maker: Maker).returns(T.nilable(String)) }
      def pickup_hint(source, maker:)
        beats = source.found_pickup
        return if beats.nil? || @options.pickup || maker.follows_plan?

        pickup_line(beats)
      end

      # The first run writes its difficulty into the plan, where it is easily forgotten.
      T::Sig::WithoutRuntime.sig { params(source: Source).returns(T.nilable(String)) }
      def ceiling_hint(source)
        plan = plan_for(source)
        level = plan ? plan.difficulty || Arranging::FULL : plan_file(source)&.difficulty
        return if @options.difficulty || level.nil? || level == Arranging::PLAYABLE
        if level == Arranging::FULL
          return "#{plan_path(source)} has no difficulty, so this is the full version. #{PLAYABLE_HINT}"
        end

        "#{plan_path(source)} asks for difficulty #{level}. For another, add --difficulty or change it there."
      end

      T::Sig::WithoutRuntime.sig { params(highlights: T::Array[T::Range[Integer]]).returns(T.nilable(String)) }
      def highlight_hint(highlights)
        return if highlights.empty?

        places = highlights.map { |numbers| Arranging::Piano::Plan.place_of(numbers) }
        "Kept fuller, as the high point: measures #{places.join(", ")}."
      end

      # Going past the twelfth fret is worth knowing about before you start.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T.nilable(String)) }
      def high_hint(tab)
        high = tab.steps.select { |step| (step.shape.frets.max || 0) > Grading::Abrsm::HIGHEST }
        return if high.empty?

        measures = high.map { |step| tab.measure_at(step.tick).number }.uniq
        highest = high.flat_map { |step| step.shape.frets }.max
        "It goes up to fret #{highest}, in #{measures.size} of #{tab.measures.size} measures."
      end

      T::Sig::WithoutRuntime.sig { params(share: T.nilable(Float)).returns(String) }
      def slower_hint(share)
        as_easy = "That is as easy as it gets"
        return "#{as_easy}." unless share

        "#{as_easy} at full speed. At #{(share * 100).round}% of the tempo " \
          "it is as easy as you asked."
      end

      # No hand gets through that at full speed.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T.nilable(String)) }
      def busy_hint(tab)
        busiest = Tabs::Data.new(tab).haste[:busiest]
        return unless busiest&.fetch(:over)

        measures = busiest[:measures].uniq.join("-")
        "The left hand needs a rest in measures #{measures}: #{busiest[:grips]} new grips a second, one after another."
      end

      # The rhythm depends on the tempo, and these are the ones that are easy to confuse.
      T::Sig::WithoutRuntime.sig { params(bpm: T.nilable(Float)).returns(T.nilable(String)) }
      def tempo_hint(bpm)
        return unless bpm

        others = TEMPO_CONFUSIONS.map { |ratio| (bpm * ratio).round }
        "Heard about #{bpm.round} beats a minute. If the rhythm is off, " \
          "try --bpm #{others.join(", ")}, or your own count."
      end
    end
  end
end
