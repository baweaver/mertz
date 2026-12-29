# typed: strict
# frozen_string_literal: true

require "tmpdir"

require_relative "piece"

module Corpus
  # How well one tab turned out.
  class Measurement < T::Struct
    extend T::Sig

    BASELINE = T.let(File.join(FOLDER, "baseline.json"), String)

    const :name, String

    # 1 to 10
    const :difficulty, Integer

    # Percent of moments with the highest note at its own pitch. In what the plain command makes of a song, percent of
    # what the soloist has, in the octave of the note before it.
    const :top_kept, Integer

    # Percent of moments with the lowest note, in any octave.
    const :bass_kept, Integer

    # Percent of notes that are there, in any octave.
    const :notes_kept, Integer

    # Notes no hand could reach.
    const :left_out, Integer

    # Notes moved an octave to avoid a jump.
    const :octaved, Integer

    # Measures with something a hand can't do.
    const :impossible, Integer

    # Hard grips.
    const :hard, Integer

    # Measures with a lot of movement.
    const :flagged, Integer

    # Whether the notes alone give the key signature.
    const :key_found, T::Boolean

    # Whether something is struck where the music strikes for the last time.
    const :end_kept, T::Boolean

    class << self
      extend T::Sig

      # Every piece as a tab, some as solos, and what the plain command makes of each.
      sig { returns(T::Array[Measurement]) }
      def all
        solos = PIECES.select { |piece| SOLOS.key?(piece.name) }
        PIECES.map { |piece| of_tab(piece) } +
          solos.map { |piece| of_solo(piece) } +
          PIECES.flat_map { |piece| of_made(piece) }
      end

      # What a player gets without options, and those of the levels that are another tab.
      sig { params(piece: Piece).returns(T::Array[Measurement]) }
      def of_made(piece)
        maker = piece.maker
        tabs = {plain: maker.tab, **maker.levels}.to_a.uniq { |_, tab| tab.spans }
        tabs.map { |level, tab| of_version(tab, piece:, name: "#{piece.name} (#{level})") }
      end

      sig { params(piece: Piece).returns(Measurement) }
      def of_tab(piece)
        tab = piece.tab
        top = percent(moments(piece)) { |tick, pitches|
          heard_in(tab).fetch(tick, []).include?(pitches.max)
        }
        measure(tab, piece:, name: piece.name, top_kept: top)
      end

      sig { params(piece: Piece).returns(Measurement) }
      def of_solo(piece)
        tab = piece.solo
        top_kept = percent(sung(piece)) { |tick, pitch| same_name?(pitch, among: [*tab.markings.lead[tick]]) }
        measure(tab, piece:, name: "#{piece.name} (solo)", top_kept:)
      end

      sig { returns(T::Array[Measurement]) }
      def baseline = JSON.parse(File.read(BASELINE), symbolize_names: true).map { |row| new(**row) }

      sig { params(rows: T::Array[Measurement]).void }
      def save_baseline(rows)
        File.write(BASELINE, "#{JSON.pretty_generate(rows.map(&:serialize))}\n")
      end

      private

      # Mertz chose the key itself, and a tune that came down as a whole isn't lost.
      sig { params(tab: Mertz::Tabs::Tab, piece: Piece, name: String).returns(Measurement) }
      def of_version(tab, piece:, name:)
        moved = piece.with(transpose: tab.result.transpose)
        measure(tab, piece: moved, name:, top_kept: soloist_kept(tab, piece:) || highest_kept(tab, piece: moved))
      end

      sig { params(tab: Mertz::Tabs::Tab, piece: Piece).returns(Integer) }
      def highest_kept(tab, piece:)
        heard = heard_in(tab)
        percent(moments(piece)) { |tick, pitches| same_name?(pitches.max, among: heard.fetch(tick, [])) }
      end

      # Nil if nobody has a part of his or her own over the others. The highest note is often the piano's then, and it
      # doesn't matter where that goes.
      sig { params(tab: Mertz::Tabs::Tab, piece: Piece).returns(T.nilable(Integer)) }
      def soloist_kept(tab, piece:)
        track = Mertz::Voices::Soloist.in(Mertz::Songs::Midi.read(piece.midi))&.track or return
        (100 * Mertz::Voices::TopLine.new(plain(piece), tracks: [track]).carried(tab)).floor
      end

      # As it is arranged, with trills as one turn and a rolled chord in one place.
      sig { params(piece: Piece).returns(Mertz::Songs::Midi::Song) }
      def plain(piece)
        Mertz::Voices::Rolls.new(Mertz::Voices::Trills.new(Mertz::Songs::Midi.read(piece.midi)).call).call
      end

      # Whether something is struck where the music strikes for the last time. A chord that is rolled out has its first
      # half there.
      sig { params(tab: Mertz::Tabs::Tab, piece: Piece).returns(T::Boolean) }
      def end_kept?(tab, piece:)
        starts = plain(piece).snapped.flatten(1).map(&:first)
        T.must(tab.steps.last).tick >= [T.must(starts.max), T.must(moments(piece).keys.max)].min
      end

      # The tune of a solo, transposed: the highest note at each moment, of the voice if there is one.
      sig { params(piece: Piece).returns(T::Array[[Integer, Integer]]) }
      def sung(piece)
        return moments(piece).map { |tick, pitches| [tick, T.must(pitches.max)] } if SOLOS[piece.name] != :voice

        # Bars 27 to 29 also have a lower line, for a singer who doesn't reach the upper one.
        voice = T.must(Mertz::Songs::Midi.read(piece.midi).parts.first).group_by(&:first)
        voice.map { |start, notes| [start, T.must(notes.map(&:last).max) + piece.transpose] }
      end

      sig do
        params(
          tab: Mertz::Tabs::Tab,
          piece: Piece,
          name: String,
          top_kept: Integer
        )
          .returns(Measurement)
      end
      def measure(tab, piece:, name:, top_kept:)
        report = audit(tab)
        new(
          name:,
          difficulty: tab.level,
          top_kept:,
          bass_kept: bass_kept(tab, piece:),
          notes_kept: notes_kept(tab, piece:),
          left_out: tab.result.dropped.size,
          octaved: tab.result.octaved.values.sum,
          impossible: report.impossible.size,
          hard: report.hard_grips.size,
          flagged: report.rows.count(&:flagged),
          key_found: key_found?(piece),
          end_kept: end_kept?(tab, piece:)
        )
      end

      sig { params(tab: Mertz::Tabs::Tab, piece: Piece).returns(Integer) }
      def bass_kept(tab, piece:)
        heard = heard_in(tab)
        percent(moments(piece)) { |tick, pitches|
          same_name?(pitches.min, among: heard.fetch(tick, []))
        }
      end

      sig { params(tab: Mertz::Tabs::Tab, piece: Piece).returns(Integer) }
      def notes_kept(tab, piece:)
        heard = heard_in(tab)
        notes = moments(piece).flat_map { |tick, pitches| pitches.map { |pitch| [tick, pitch] } }
        percent(notes) { |tick, pitch| same_name?(pitch, among: heard.fetch(tick, [])) }
      end

      # The original, transposed: tick => pitches struck there.
      sig { params(piece: Piece).returns(T::Hash[Integer, T::Array[Integer]]) }
      def moments(piece)
        notes, = Mertz::Songs::Midi.quantise(Mertz::Songs::Midi.read(piece.midi).notes)
        notes.group_by(&:first).transform_values { |struck|
          struck.map { |_, _, pitch| pitch + piece.transpose }
        }
      end

      # What a player would sound: tick => pitches struck there.
      sig { params(tab: Mertz::Tabs::Tab).returns(T::Hash[Integer, T::Array[Integer]]) }
      def heard_in(tab) = tab.steps.to_h { |step| [step.tick, step.shape.pitches] }

      sig { params(pitch: Integer, among: T::Array[Integer]).returns(T::Boolean) }
      def same_name?(pitch, among:) = among.any? { |other| (other - pitch) % Mertz::OCTAVE == 0 }

      # Rounded down, so 100 means every one of them.
      sig do
        params(
          items: T::Enumerable[T.untyped],
          test: T.proc.params(first: T.untyped, second: T.untyped).returns(T::Boolean)
        )
          .returns(Integer)
      end
      def percent(items, &test) = 100 * T.unsafe(items).count(&test) / items.count

      sig { params(tab: Mertz::Tabs::Tab).returns(Mertz::Judging::Audit) }
      def audit(tab)
        Dir.mktmpdir do |folder|
          path = File.join(folder, "tab.musicxml")
          Mertz::Tabs::Export.write(tab, path:)
          Mertz::Judging::Audit.new(path)
        end
      end

      sig { params(piece: Piece).returns(T::Boolean) }
      def key_found?(piece)
        song = Mertz::Songs::Midi.read(piece.midi)
        weights = Array.new(Mertz::OCTAVE, 0.0)
        song.notes.each { |start, stop, pitch| weights[pitch % Mertz::OCTAVE] += stop - start }
        Mertz::Theory::Key.from_weights(weights).signature == T.must(song.keys.first).last
      end
    end

    # Which way each number goes when a result gets worse.
    WORSE = T.let(
      {
        "difficulty" => 1,
        "top_kept" => -1,
        "bass_kept" => -1,
        "notes_kept" => -1,
        "left_out" => 1,
        "octaved" => 1,
        "impossible" => 1,
        "hard" => 1,
        "flagged" => 1
      }.freeze,
      T::Hash[String, Integer]
    )

    # What got worse since an earlier measurement, such as "left_out 0 -> 2".
    sig { params(earlier: Measurement).returns(T::Array[String]) }
    def worse_than(earlier)
      now, before = serialize, earlier.serialize
      worse = WORSE.filter_map do |name, direction|
        change = now.fetch(name) - before.fetch(name)
        "#{name} #{before[name]} -> #{now[name]}" if (change * direction).positive?
      end

      worse << "key_found true -> false" if earlier.key_found && !key_found
      worse << "end_kept true -> false" if earlier.end_kept && !end_kept
      worse
    end

    HEADINGS = T.let(
      %w[
        difficulty
        top_kept
        bass_kept
        notes_kept
        left_out
        octaved
        impossible
        hard
        flagged
        key_found
        end_kept
      ].freeze,
      T::Array[String]
    )
    NAME_WIDTH = 40
    COLUMN_WIDTH = 11

    sig { returns(String) }
    def self.headings
      " " * NAME_WIDTH + HEADINGS.map { |heading| heading.rjust(COLUMN_WIDTH) }.join
    end

    # One line of a table under those headings.
    sig { returns(String) }
    def to_s
      values = [
        difficulty,
        top_kept,
        bass_kept,
        notes_kept,
        left_out,
        octaved,
        impossible,
        hard,
        flagged,
        key_found,
        end_kept
      ]
      name.ljust(NAME_WIDTH) + values.map { |value| value.to_s.rjust(COLUMN_WIDTH) }.join
    end
  end
end
