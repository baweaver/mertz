# typed: strict
# frozen_string_literal: true

module Mertz
  module Songs
    # A MusicXML score as a song, with a track for each staff.
    module FromScore
      extend T::Sig

      sig { params(score: Scores::Score).returns(Midi::Song) }
      def self.from(score)
        staves = staves(score)
        Midi::Song.new(
          tracks: staves.map { |notes| notes.map { |note| span(note) } },
          tempos: tempos(score),
          meters: meters(score),
          pickup: (pickup(score) * BEAT).round,
          keys: [[0.0, T.must(score.bars.first).fifths]],
          dynamics: Array.new(staves.size) { dynamics(score) },
          words: score.words.map { |onset, said| [(onset * BEAT).round, said] }.uniq
        )
      end

      # The notes of each staff, in the order of the page.
      sig { params(score: Scores::Score).returns(T::Array[T::Array[Scores::Note]]) }
      def self.staves(score)
        order = score.document.root.get_elements("part").map { |part| part.attributes["id"] }
        staves = score.notes.group_by { |note| [note.part, note.staff] }
        staves.sort_by { |(part, staff), _| [order.index(part) || 0, staff] }.map(&:last)
      end

      # The printed dynamics that this can also play and print. Each voice may repeat them.
      sig { params(score: Scores::Score).returns(T::Array[Dynamics::Change]) }
      def self.dynamics(score)
        known = score.dynamics.select { |_, name| Dynamics::USUAL.key?(name) }
        placed = known.map { |onset, name| [(onset * BEAT).round, name] }
        Dynamics.merged(placed.sort.uniq(&:first))
      end

      # The length of an opening measure that is shorter than its meter, in quarter notes.
      sig { params(score: Scores::Score).returns(Float) }
      def self.pickup(score)
        first = T.must(score.bars.first)
        full = Rational(4 * first.beats, first.beat_type)
        first.length < full ? first.length.to_f : 0.0
      end

      sig { params(note: Scores::Note).returns([Integer, Integer, Integer]) }
      def self.span(note) = [(note.onset * BEAT).round, (note.finish * BEAT).round, note.midi]

      # What a program would play it at, since words like Lento have no number.
      sig { params(score: Scores::Score).returns(T::Array[[Float, Float]]) }
      def self.tempos(score)
        written = score.tempos.map { |onset, bpm| [(onset * BEAT).to_f, bpm] }
        # The last of several in one place is the one that counts.
        changes = written.to_h.sort
        first = changes.first
        return [[0.0, Midi::DEFAULT_TEMPO]] unless first

        [[0.0, first.last], *changes.drop(1)]
      end

      # A measure that is split in two at a repeat gets a meter for each part, so that the
      # barlines after it stay where they are. A short one at either end is a pickup, or
      # what the pickup took from the last measure.
      sig { params(score: Scores::Score).returns(T::Array[[Integer, Integer, Integer]]) }
      def self.meters(score)
        ends = [score.bars.first, score.bars.last]
        meters = score.bars.map { |bar|
          beats, beat_type = ends.include?(bar) ? [bar.beats, bar.beat_type] : meter(bar)
          [(bar.start * BEAT).round, beats, beat_type]
        }
        changes = meters.chunk_while { |one, other| one.drop(1) == other.drop(1) }
        changes.map { |same| T.must(same.first) }
      end

      # What a measure's length amounts to, such as 2/4 for two beats of a measure in 3/4.
      sig { params(bar: Scores::Bar).returns([Integer, Integer]) }
      def self.meter(bar)
        length = bar.length / 4
        return [bar.beats, bar.beat_type] if length == Rational(bar.beats, bar.beat_type)

        beat_type = [bar.beat_type, length.denominator].max
        [(length * beat_type).to_i, beat_type]
      end
    end
  end
end
