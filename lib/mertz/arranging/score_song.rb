# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    # A MusicXML score as a song, with a track for each staff.
    module ScoreSong
      extend T::Sig

      sig { params(score: Score).returns(Midi::Song) }
      def self.from(score)
        staves = score.notes.group_by { |note| [note.part, note.staff] }.values
        Midi::Song.new(
          tracks: staves.map { |notes| notes.map { |note| span(note) } },
          tempos: tempos(score),
          meters: meters(score),
          keys: [[0.0, T.must(score.bars.first).fifths]],
          dynamics: Array.new(staves.size) { dynamics(score) }
        )
      end

      # The printed dynamics that this can also play and print. Each voice may repeat them.
      sig { params(score: Score).returns(T::Array[Dynamics::Change]) }
      def self.dynamics(score)
        known = score.dynamics.select { |_, name| Dynamics::USUAL.key?(name) }
        placed = known.map { |onset, name| [(onset * BEAT).round, name] }
        Dynamics.merged(placed.sort.uniq(&:first))
      end

      # The length of an opening measure that is shorter than its meter, in quarter notes.
      sig { params(score: Score).returns(Float) }
      def self.pickup(score)
        first = T.must(score.bars.first)
        full = Rational(4 * first.beats, first.beat_type)
        first.length < full ? first.length.to_f : 0.0
      end

      sig { params(note: Note).returns([Integer, Integer, Integer]) }
      def self.span(note) = [(note.onset * BEAT).round, (note.finish * BEAT).round, note.midi]

      # What a program would play it at, since words like Lento have no number.
      sig { params(score: Score).returns(T::Array[[Float, Float]]) }
      def self.tempos(score)
        written = score.tempos.map { |onset, bpm| [(onset * BEAT).to_f, bpm] }
        # The last of several in one place is the one that counts.
        changes = written.to_h.sort
        first = changes.first
        return [[0.0, Midi::DEFAULT_TEMPO]] unless first

        [[0.0, first.last], *changes.drop(1)]
      end

      sig { params(score: Score).returns(T::Array[[Integer, Integer, Integer]]) }
      def self.meters(score)
        changes = score.bars.chunk_while { |bar, following|
          [bar.beats, bar.beat_type] == [following.beats, following.beat_type]
        }
        changes.map { |same|
          bar = T.must(same.first)
          [(bar.start * BEAT).round, bar.beats, bar.beat_type]
        }
      end
    end
  end
end
