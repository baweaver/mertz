# typed: strict
# frozen_string_literal: true

module Mertz
  module Voices
    # A chord that is too wide for a hand is rolled, and a file writes that out as two chords right after each other.
    # The pedal holds both for as long as nothing else comes, which the file doesn't say. So they become one chord
    # that rings. The halves are closer than a sixteenth. What comes a sixteenth later was written as the next note, and
    # a short note that steps to the next one is part of the tune. Both stay as they are.
    class Rolls
      extend T::Sig

      # In ticks: what the second half comes sooner than, how long nothing follows, and how long it rings at most.
      SOON = T.let(BEAT / 4, Integer)
      SILENCE = T.let(BEAT * 3 / 2, Integer)
      LONGEST = T.let(2 * BAR, Integer)

      STEP = 2

      Note = T.type_alias { [Songs::Midi::Tick, Songs::Midi::Tick, Integer] }

      T::Sig::WithoutRuntime.sig { params(song: Songs::Midi::Song).void }
      def initialize(song)
        @song = song
        @starts = T.let(song.notes.map(&:first).uniq.sort, T::Array[Songs::Midi::Tick])
      end

      T::Sig::WithoutRuntime.sig { returns(Songs::Midi::Song) }
      def call
        moves = rolled
        return @song if moves.empty?

        tracks = @song.tracks.map { |track|
          track
            .map { |start, stop, pitch|
              to, until_ = moves[start]
              to && until_ ? [to, [stop, until_].max, pitch] : [start, stop, pitch]
            }
            .sort
        }
        @song.with_tracks(tracks)
      end

      private

      # Where a half starts => where the chord does, and how long it rings.
      T::Sig::WithoutRuntime.sig { returns(T::Hash[Songs::Midi::Tick, [Songs::Midi::Tick, Songs::Midi::Tick]]) }
      def rolled
        chords = @starts.slice_when { |one, other| other - one >= SOON }.to_a
        chords.each_with_index.with_object({}) do |(halves, index), moves|
          first = halves.fetch(0)
          following = chords[index + 1]&.first || first + LONGEST
          next unless rolled?(halves, following:)

          halves.each { |half| moves[half] = [first, [following, first + LONGEST].min] }
        end
      end

      # Whether these are the halves of one chord, with silence after it.
      T::Sig::WithoutRuntime.sig {
        params(halves: T::Array[Songs::Midi::Tick], following: Songs::Midi::Tick).returns(T::Boolean)
      }
      def rolled?(halves, following:)
        first, last = halves.fetch(0), halves.fetch(-1)
        return false if halves.one? || last - first >= SOON || following - last < SILENCE

        !steps?(notes_at(first), halves.drop(1).flat_map { |half| notes_at(half) })
      end

      T::Sig::WithoutRuntime.sig { params(tick: Songs::Midi::Tick).returns(T::Array[Note]) }
      def notes_at(tick)
        @notes_at ||= T.let(@song.notes.group_by(&:first), T.nilable(T::Hash[Songs::Midi::Tick, T::Array[Note]]))
        @notes_at.fetch(tick)
      end

      T::Sig::WithoutRuntime.sig { params(first: T::Array[Note], second: T::Array[Note]).returns(T::Boolean) }
      def steps?(first, second)
        first.product(second).any? { |one, other| (one.last - other.last).abs.between?(1, STEP) }
      end
    end
  end
end
