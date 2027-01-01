# typed: strict
# frozen_string_literal: true

module Mertz
  module Harmonizing
    # A bass note proposed under one harmony. pitch is nil when the line already
    # states its own bass there, or when nothing the hand can reach will fit.
    class BassNote < T::Struct
      const :harmony, Harmony
      const :pitch, T.nilable(Theory::Pitch)
      const :reason, String
      const :cost, Float, default: 0.0
    end

    # Writes the bass that a solo line implies, for violin and cello pieces. It moves
    # with the harmony, prefers steps, and lands on the root at the end.
    class BassWriter
      extend T::Sig

      # What it costs to put each tone of the chord in the bass.
      ROLE_COST = T.let(
        {root: 0.0, third: 0.3, fifth: 0.9, seventh: 0.7, fourth: 1.2, ninth: 1.5}.freeze,
        T::Hash[Symbol, Float]
      )

      # The first and last chord cost this many times as much.
      AT_THE_ENDS = 3

      # Saved by an open string.
      OPEN_STRING = 0.15

      # Leaving a chord without a bass.
      NO_BASS = 2.0

      # G3, the open third string
      HIGHEST = 55

      # The fewest semitones to leave under the line.
      ROOM = 3

      # A line states its own bass with a note below LOW_NOTE and this far under the rest.
      LOW_NOTE = 57
      BASS_GAP = 5

      # Semitones from one bass note to the next => what the move costs.
      MOTION_COST = T.let(
        {
          0 => 0.2,
          1 => 0.0,
          2 => 0.0,
          3 => 0.3,
          4 => 0.3,
          5 => 0.3,
          6 => 0.45,
          7 => 0.45,
          12 => 0.5
        }.freeze,
        T::Hash[Integer, Float]
      )
      WIDE_MOTION = 0.9

      T::Sig::WithoutRuntime.sig {
        params(score: Scores::Score, fretboard: Guitar::Fretboard, harmonies: T.nilable(T::Array[Harmony])).void
      }
      def initialize(score, fretboard: Guitar::Fretboard.new, harmonies: nil)
        @score = score
        @fretboard = fretboard
        @harmonies = T.let(harmonies || ChordFinder.new(score).changes, T::Array[Harmony])
      end

      # One entry for each harmony.
      T::Sig::WithoutRuntime.sig { returns(T::Array[BassNote]) }
      def notes
        last = @harmonies.size - 1
        options = @harmonies.each_with_index.map { |harmony, index|
          candidates(harmony, ends: [0, last].include?(index))
        }
        Common::CheapestPath.find(options) { |path, note| note.cost + motion(path, to: note) }.last
      end

      # Writes the score with the new bass to a MusicXML file.
      T::Sig::WithoutRuntime.sig { params(path: String, symbols: T::Boolean).void }
      def write(path, symbols: true)
        added = notes.filter_map do |note|
          pitch = note.pitch or next

          Scores::AddedNote.new(
            pitch:,
            bar: note.harmony.bar,
            offset: note.harmony.onset - note.harmony.bar.start,
            duration: note.harmony.duration
          )
        end

        Scores::Writer.new(@score).write(path, notes: added, symbols: symbols ? @harmonies : [])
      end

      private

      # ends: whether this is the first or last chord, where the root matters most.
      T::Sig::WithoutRuntime.sig { params(harmony: Harmony, ends: T::Boolean).returns(T::Array[BassNote]) }
      def candidates(harmony, ends:)
        line = @score.between(from: harmony.onset, to: harmony.finish)
        return [silent(harmony, reason: "nothing sounds here")] if line.empty?
        if states_bass?(line, harmony:)
          return [silent(harmony, reason: "the line states its own bass")]
        end

        lowest = @fretboard.range.begin
        ceiling = [T.must(line.map(&:midi).min) - ROOM, HIGHEST].min
        return [silent(harmony, reason: "the line leaves no room below it")] if ceiling < lowest

        found = (lowest..ceiling).filter_map { |midi| bass_note(midi, harmony:, ends:) }
        found.empty? ? [silent(harmony, reason: "no chord tone is in reach", cost: NO_BASS)] : found
      end

      T::Sig::WithoutRuntime.sig { params(harmony: Harmony, reason: String, cost: Float).returns(BassNote) }
      def silent(harmony, reason:, cost: 0.0) = BassNote.new(harmony:, pitch: nil, reason:, cost:)

      # The bass note at this pitch, if it is in the chord and one hand can add it.
      T::Sig::WithoutRuntime.sig {
        params(midi: Integer, harmony: Harmony, ends: T::Boolean).returns(T.nilable(BassNote))
      }
      def bass_note(midi, harmony:, ends:)
        tone = harmony.chord.tone(midi % OCTAVE) or return
        times = @score.onsets(from: harmony.onset, to: harmony.finish)
        return unless times.all? { |time| @fretboard.playable?(@score.at(time).map(&:midi) | [midi]) }

        cost = ROLE_COST.fetch(tone.role) * (ends ? AT_THE_ENDS : 1)
        cost -= OPEN_STRING if @fretboard.open_strings.include?(midi)
        BassNote.new(harmony:, pitch: harmony.chord.spell(midi), reason: tone.role.to_s, cost:)
      end

      # A low chord tone at the start, well under what follows, is already the bass.
      T::Sig::WithoutRuntime.sig { params(line: T::Array[Scores::Note], harmony: Harmony).returns(T::Boolean) }
      def states_bass?(line, harmony:)
        first = T.must(line.min_by { |note| [note.onset, note.midi] })
        next_lowest = line.map(&:midi).select { |midi| midi > first.midi }.min or return false

        first.midi < LOW_NOTE &&
          next_lowest -
          first.midi >= BASS_GAP &&
          harmony.chord.include?(first.pitch.pitch_class)
      end

      T::Sig::WithoutRuntime.sig { params(path: T::Array[BassNote], to: BassNote).returns(Float) }
      def motion(path, to:)
        before, after = path.reverse_each.find(&:pitch)&.pitch, to.pitch
        return 0.0 unless before && after

        MOTION_COST.fetch((after.midi - before.midi).abs, WIDE_MOTION)
      end
    end
  end
end
