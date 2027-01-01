# typed: strict
# frozen_string_literal: true

module Mertz
  class CLI
    # The commands that look for problems.
    class Checking < Command
      extend T::Sig

      # The parts of a tab in JSON that a comparison reads.
      COMPARED = T.let(%i[effort measures steps].freeze, T::Array[Symbol])

      # Nil if the command isn't one of these.
      T::Sig::WithoutRuntime.sig { override.params(command: String).returns(T.nilable(Answer)) }
      def answer(command)
        case command
        when "check"
          check
        when "audit"
          audit
        when "compare"
          compare
        end
      end

      private

      T::Sig::WithoutRuntime.sig { returns(Answer) }
      def check
        against = @options.against
        theirs = Tabs::Reader.read(against) if against
        song = Songs::Midi.read(midi)
        pickup = Songs::Upbeat.in(song) unless @options.pickup
        reader = Judging::Proofreader.new(song, pickup: @options.pickup || pickup || 0, theirs:)
        checked(reader, pickup:)
      end

      # pickup is one that was found.
      T::Sig::WithoutRuntime.sig { params(reader: Judging::Proofreader, pickup: T.nilable(Float)).returns(Answer) }
      def checked(reader, pickup:)
        doubts = reader.doubts
        Answer.new(
          lines: [
            *(pickup_line(pickup) if pickup),
            *doubt_lines(doubts),
            "#{counted(doubts.size, "doubt")} about #{counted(reader.notes.size, "note")}. Not every one is a mistake."
          ],
          data: doubts.map { |doubt|
            {bar: doubt.measure, note: doubt.name, kind: doubt.kind, reason: doubt.reason}
          }
        )
      end

      T::Sig::WithoutRuntime.sig { params(doubts: T::Array[Judging::Doubt]).returns(T::Array[String]) }
      def doubt_lines(doubts)
        lines = doubts.map { |doubt|
          format("bar %-4s %-4s %-9s %s", doubt.measure, doubt.name, doubt.kind, doubt.reason)
        }
        lines.tally.map { |line, count| count > 1 ? "#{line} (#{count} times)" : line }
      end

      # Tabs of the same music next to each other, in numbers and in a picture.
      T::Sig::WithoutRuntime.sig { returns(Answer) }
      def compare
        names = @arguments.empty? ? [argument(0, what: "tabs written with -o song.json")] : @arguments
        check_outputs(@options.files, from: names, kinds: %w[.svg])
        versions = names.map { |name| version(name) }
        @options.files.each { |path|
          File.write(path, Tabs::Contour.new(versions, measures: @options.measures).to_s)
        }
        Answer.new(
          lines: [*versions.map { |version| numbers(version) }, *@options.files.map { |path| "Wrote #{path}." }],
          data: versions.map { |version| {name: version.name, **version.tab.fetch(:effort)} }
        )
      end

      T::Sig::WithoutRuntime.sig { params(version: Tabs::Contour::Version).returns(String) }
      def numbers(version)
        hands, musicality = version.tab.fetch(:effort).values_at(:hands, :musicality)
        format("%-40s hands %.1f of 10, musicality %s", version.name, hands, musicality[:score] || "unknown")
      end

      T::Sig::WithoutRuntime.sig { params(name: String).returns(Tabs::Contour::Version) }
      def version(name)
        raise Error, "#{name}: no such file" unless File.file?(name)

        tab = JSON.parse(File.read(name, encoding: "UTF-8").scrub, symbolize_names: true)
        unless tab.is_a?(Hash) && COMPARED.all? { |part| tab.key?(part) }
          raise Error, "#{name} isn't a tab that Mertz wrote with -o song.json"
        end

        Tabs::Contour::Version.new(name: File.basename(name, ".json"), tab:)
      rescue JSON::ParserError
        raise Error, "#{name} isn't a tab that Mertz wrote with -o song.json"
      end

      T::Sig::WithoutRuntime.sig { returns(Answer) }
      def audit
        path = argument(0, what: "a tab in MusicXML")
        # The same checks as every other score.
        Scores::Reader.parse(path)
        report = Judging::Audit.new(path)
        Answer.new(lines: audit_lines(report), data: audit_data(report))
      end

      T::Sig::WithoutRuntime.sig { params(report: Judging::Audit).returns(T::Array[String]) }
      def audit_lines(report)
        flagged = report.rows.select(&:flagged)
        hurried, impossible, grips = report.hurried, report.impossible, report.hard_grips
        [
          *flagged.map { |row| movement(row) },
          *hurried.map { |bar, beats| "bar #{bar}: no time to get to beat #{beat_names(beats)}" },
          *impossible.map { |bar, reasons| "bar #{bar}: impossible, #{reasons.uniq.join("; ")}" },
          *grips.map { |grip|
            "bar #{grip.measure} beat #{beat_name(grip.beat)}: hard grip #{grip.frets}"
          },
          "#{flagged.size} of #{report.rows.size} measures flagged, " \
            "#{counted(hurried.values.sum(&:size), "hurried move")}, " \
            "#{impossible.size} impossible, #{counted(grips.size, "hard grip")}"
        ]
      end

      T::Sig::WithoutRuntime.sig { params(row: Judging::Audit::Row).returns(String) }
      def movement(row)
        "bar #{row.measure}: #{row.moves} hand moves, #{row.travel} frets of travel, #{row.leaps} string leaps"
      end

      T::Sig::WithoutRuntime.sig { params(beats: T::Array[Float]).returns(String) }
      def beat_names(beats) = beats.map { |beat| beat_name(beat) }.join(", ")

      T::Sig::WithoutRuntime.sig { params(report: Judging::Audit).returns(T::Hash[Symbol, T.untyped]) }
      def audit_data(report)
        {
          flagged: report.rows.select(&:flagged).map { |row|
            {bar: row.measure, moves: row.moves, travel: row.travel, leaps: row.leaps}
          },
          hurried: report.hurried,
          impossible: report.impossible,
          hard_grips: report.hard_grips.map { |grip|
            {bar: grip.measure, beat: grip.beat, frets: grip.frets}
          }
        }
      end
    end
  end
end
