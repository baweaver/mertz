# typed: strict
# frozen_string_literal: true

module Mertz
  class CLI
    # The commands that look for problems.
    class Checking < Command
      extend T::Sig

      # Nil if the command isn't one of these.
      sig { override.params(command: String).returns(T.nilable(Answer)) }
      def answer(command)
        case command
        when "check"
          check
        when "audit"
          audit
        end
      end

      private

      sig { returns(Answer) }
      def check
        against = @options.against
        theirs = Arranging::TabReader.read(against) if against
        song = Arranging::Midi.read(midi)
        reader = Arranging::Proofreader.new(song, pickup: @options.pickup || 0, theirs:)
        doubts = reader.doubts
        Answer.new(
          lines: [
            *doubt_lines(doubts),
            "#{doubts.size} doubts about #{reader.notes.size} notes. Not every one is a mistake."
          ],
          data: doubts.map { |doubt|
            {bar: doubt.measure, note: doubt.name, kind: doubt.kind, reason: doubt.reason}
          }
        )
      end

      sig { params(doubts: T::Array[Arranging::Doubt]).returns(T::Array[String]) }
      def doubt_lines(doubts)
        lines = doubts.map { |doubt|
          format("bar %-4s %-4s %-9s %s", doubt.measure, doubt.name, doubt.kind, doubt.reason)
        }
        lines.tally.map { |line, count| count > 1 ? "#{line} (#{count} times)" : line }
      end

      sig { returns(Answer) }
      def audit
        path = argument(0, what: "a tab in MusicXML")
        # The same checks as every other score.
        ScoreReader.text_of(path)
        report = Arranging::Audit.new(path)
        Answer.new(lines: audit_lines(report), data: audit_data(report))
      end

      sig { params(report: Arranging::Audit).returns(T::Array[String]) }
      def audit_lines(report)
        flagged = report.rows.select(&:flagged)
        impossible, grips = report.impossible, report.hard_grips
        [
          *flagged.map { |row|
            "bar #{row.measure}: #{row.moves} hand moves, " \
              "#{row.travel} frets of travel, #{row.leaps} string leaps"
          },
          *impossible.map { |bar, reasons| "bar #{bar}: impossible, #{reasons.uniq.join("; ")}" },
          *grips.map { |grip|
            "bar #{grip.measure} beat #{beat_name(grip.beat)}: hard grip #{grip.frets}"
          },
          "#{flagged.size} of #{report.rows.size} measures flagged, " \
            "#{impossible.size} impossible, #{grips.size} hard grips"
        ]
      end

      sig { params(report: Arranging::Audit).returns(T::Hash[Symbol, T.untyped]) }
      def audit_data(report)
        {
          flagged: report.rows.select(&:flagged).map { |row|
            {bar: row.measure, moves: row.moves, travel: row.travel, leaps: row.leaps}
          },
          impossible: report.impossible,
          hard_grips: report.hard_grips.map { |grip|
            {bar: grip.measure, beat: grip.beat, frets: grip.frets}
          }
        }
      end
    end
  end
end
