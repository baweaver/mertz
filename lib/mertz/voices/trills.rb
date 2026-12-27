# typed: strict
# frozen_string_literal: true

module Mertz
  module Voices
    # A trill that a file writes out, as many quick notes that go back and forth between two neighbors.
    # Over an accompaniment no guitar can play that, and it isn't what a trill is for: it keeps a long
    # note alive. So it becomes the note, begun with one turn to its neighbor and back.
    class Trills
      extend T::Sig

      # Semitones between the two notes, how many strokes it takes, and how long one lasts at most, in
      # seconds.
      NEIGHBOR = 2
      FEWEST = 6
      QUICK = 0.15

      # The note, its neighbor and the note again.
      TURN = 2

      Track = T.type_alias { T::Array[[Songs::Midi::Tick, Songs::Midi::Tick, Integer]] }

      sig { params(song: Songs::Midi::Song).void }
      def initialize(song)
        @song = song
        @clock = T.let(Songs::Clock.new(song.tempos.map { |tick, bpm| [tick.to_i, bpm] }), Songs::Clock)
      end

      sig { returns(Songs::Midi::Song) }
      def call
        Songs::Midi::Song.new(
          tracks: @song.tracks.map { |track| tamed(track) },
          tempos: @song.tempos,
          meters: @song.meters,
          dynamics: @song.dynamics,
          words: @song.words,
          keys: @song.keys
        )
      end

      private

      sig { params(track: Track).returns(Track) }
      def tamed(track)
        found = trills_in(track)
        return track if found.empty?

        gone = found.flat_map { |trill| trill.drop(TURN) }.to_set
        long = found.map { |trill| [T.must(trill[TURN]).first, T.must(trill.last)[1], T.must(trill.first).last] }
        [*track.reject { |note| gone.include?(note) }, *long].sort
      end

      # Every trill in every voice of a track. Two of them may go on at once, as in octaves.
      sig { params(track: Track).returns(T::Array[Track]) }
      def trills_in(track)
        left = track.sort
        by_pitch = left.group_by(&:last)
        found = T.let([], T::Array[Track])
        used = T.let(Set.new, T::Set[[Songs::Midi::Tick, Songs::Midi::Tick, Integer]])
        left.each do |note|
          next if used.include?(note)

          trill = neighbors_of(note.last).map { |other| strokes(note, other:, by_pitch:) }.max_by(&:size)
          next if trill.nil? || trill.size < FEWEST

          found << trill
          used.merge(trill)
        end

        found
      end

      sig { params(pitch: Integer).returns(T::Array[Integer]) }
      def neighbors_of(pitch) = (1..NEIGHBOR).flat_map { |by| [pitch + by, pitch - by] }

      # From one to the other and back, for as long as each comes when the last one is over.
      sig {
        params(
          note: [Songs::Midi::Tick, Songs::Midi::Tick, Integer],
          other: Integer,
          by_pitch: T::Hash[Integer, Track]
        )
          .returns(Track)
      }
      def strokes(note, other:, by_pitch:)
        line = [note]
        loop do
          last = line.last
          pitch = last.last == other ? note.last : other
          same = by_pitch.fetch(pitch, [])
          following = same.bsearch { |start, _, _| start > last.first }
          break line unless following && quick?(last.first, following.first)

          line << following
        end
      end

      sig { params(one: Songs::Midi::Tick, other: Songs::Midi::Tick).returns(T::Boolean) }
      def quick?(one, other) = @clock.seconds_at(other.to_i) - @clock.seconds_at(one.to_i) <= QUICK
    end
  end
end
