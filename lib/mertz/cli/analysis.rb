# typed: strict
# frozen_string_literal: true

module Mertz
  class CLI
    # The commands that say what is in a piece of music.
    class Analysis < Command
      extend T::Sig

      # How many results to print when no limit is given.
      KEYS_SHOWN = 5

      # Nil if the command isn't one of these.
      T::Sig::WithoutRuntime.sig { override.params(command: String).returns(T.nilable(Answer)) }
      def answer(command)
        case command
        when "chords"
          chords
        when "keys"
          keys
        when "parallels"
          parallels
        when "scale"
          scale
        end
      end

      private

      T::Sig::WithoutRuntime.sig { returns(Answer) }
      def chords
        finder = Harmonizing::ChordFinder.new(score)
        changes = finder.changes.group_by(&:bar)
        bars = finder.measures.map { |main| [main, changes.fetch(main.bar)] }
        Answer.new(
          lines: bars.map { |main, inside| chord_line(main, inside:) },
          data: bars.map { |main, inside| chord_data(main, inside:) }
        )
      end

      T::Sig::WithoutRuntime.sig {
        params(main: Harmonizing::Harmony, inside: T::Array[Harmonizing::Harmony]).returns(String)
      }
      def chord_line(main, inside:)
        line = format("bar %-4s %-9s %-7s", main.bar.number, main.chord, main.confidence)
        line += " or #{main.alternatives.join(", ")}" unless main.confidence == :clear
        if inside.size > 1
          beats = inside.map { |harmony| "beat #{beat_name(harmony.beat)} #{harmony.chord}" }
          line += " | #{beats.join(", ")}"
        end

        strangers = embellishments_in(inside)
        strangers.empty? ? line : "#{line} | outside the chord: #{strangers.join(", ")}"
      end

      T::Sig::WithoutRuntime.sig {
        params(main: Harmonizing::Harmony, inside: T::Array[Harmonizing::Harmony]).returns(T::Hash[Symbol, T.untyped])
      }
      def chord_data(main, inside:)
        {
          bar: main.bar.number,
          chord: main.chord.to_s,
          confidence: main.confidence,
          margin: main.margin,
          alternatives: main.alternatives.map(&:to_s),
          changes: inside.map { |harmony|
            {beat: harmony.beat.to_f.round(2), chord: harmony.chord.to_s}
          },
          embellishments: embellishments_in(inside)
        }
      end

      T::Sig::WithoutRuntime.sig { params(harmonies: T::Array[Harmonizing::Harmony]).returns(T::Array[String]) }
      def embellishments_in(harmonies) = harmonies
        .flat_map(&:embellishments)
        .map { |extra| "#{extra.note.pitch} #{extra.kind}" }
        .uniq

      T::Sig::WithoutRuntime.sig { returns(Answer) }
      def keys
        advisor = Harmonizing::KeyAdvisor.new(score)
        places = advisor.placements(limit: @options.limit || KEYS_SHOWN)
        Answer.new(
          lines: ["Source key: #{advisor.home}", *places.map { |place| key_line(place) }],
          data: {source_key: advisor.home.to_s, placements: places.map { |place| key_data(place) }}
        )
      end

      T::Sig::WithoutRuntime.sig { params(place: Harmonizing::Placement).returns(String) }
      def key_line(place)
        format(
          "%-40s %3d%% in range, %3d%% playable, open basses: %s",
          place,
          (100 * place.in_range).floor,
          (100 * place.playable).floor,
          place.open_basses.empty? ? "none" : place.open_basses.join(", ")
        )
      end

      T::Sig::WithoutRuntime.sig { params(place: Harmonizing::Placement).returns(T::Hash[Symbol, T.untyped]) }
      def key_data(place)
        {
          key: place.key.to_s,
          tuning: place.tuning,
          semitones: place.semitones,
          in_range: place.in_range,
          above_twelfth: place.above_twelfth,
          open_basses: place.open_basses,
          playable: place.playable,
          effort: place.effort,
          score: place.score
        }
      end

      T::Sig::WithoutRuntime.sig { returns(Answer) }
      def parallels
        found = Theory::VoiceLeading.parallels(score)
        lines = found.map { |parallel|
          "bar #{parallel.bar}: parallel #{parallel.interval}, #{parallel.from} to #{parallel.to}"
        }
        lines = ["No parallel fifths or octaves between the outer voices."] if found.empty?
        Answer.new(
          lines:,
          data: found.map { |parallel|
            {bar: parallel.bar, interval: parallel.interval, from: parallel.from, to: parallel.to}
          }
        )
      end

      T::Sig::WithoutRuntime.sig { returns(Answer) }
      def scale
        found = Theory::Scale[argument(0, what: "a note to start on"), @arguments[1] || :major]
        chords = found.steps.size == Theory::Scale::DEGREES ? found.chords.map(&:to_s) : []
        lines = ["#{found}: #{found.notes.join(" ")}"]
        lines << "Chords: #{chords.join(" ")}" if chords.any?
        Answer.new(lines:, data: {scale: found.to_s, notes: found.notes.map(&:to_s), chords:})
      end
    end
  end
end
