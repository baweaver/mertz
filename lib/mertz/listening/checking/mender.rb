# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Checking
      # Mends a song where a tab of it sounds wrong. It only takes notes away or moves them. What is
      # missing comes from measures that are alike, in Repeats. To fill a gap with the loudest sound in
      # it struck what was still ringing again and again.
      class Mender
        extend T::Sig

        Spans = T.type_alias { T::Array[Span] }

        # Ticks after the start of a sudden burst in which its notes go.
        BURST = 24

        # Semitones from the notes around it that a note of the tune may be.
        NEAR = 7

        # After so many rounds hardly anything changes.
        ROUNDS = 2

        # The song of a recording, mended until a tab of it sounds right. What is certain needs no
        # mending.
        T::Sig::WithoutRuntime.sig { params(reading: Sections::Reading, title: String).returns(Songs::Midi::Song) }
        def self.song_of(reading, title:)
          first = reading.song
          return first if reading.certain?

          # A few notes more or less don't change the key.
          tuning, transpose = Arranging::Solo::Reducer.new(first, title:, tune: :line).setting
          ROUNDS.times.reduce(first) do |song, _|
            tab = Arranging::Solo::Reducer.new(song, title:, tune: :line).call(tuning:, transpose:)
            witness = Witness.for(reading, tab:)
            new(reading, witness:).call(song, oddities: Judging::Oddities.in(tab, witness:))
          end
        end

        T::Sig::WithoutRuntime.sig { params(reading: Sections::Reading, witness: Witness).void }
        def initialize(reading, witness:)
          @ear = T.let(reading.ear, Sections::Ear)
          @grid = T.let(reading.grid, Timing::Grid)
          @witness = witness
        end

        T::Sig::WithoutRuntime.sig do
          params(song: Songs::Midi::Song, oddities: T::Array[Judging::Oddity])
            .returns(Songs::Midi::Song)
        end
        def call(song, oddities:)
          tune, others = song.tracks.map { |track| track.map { |start, stop, pitch| [start.to_i, stop.to_i, pitch] } }
          tune, others = T.must(tune), T.must(others)
          oddities.each { |oddity| mend(oddity, tune:, others:) }
          Songs::Midi::Song.new(
            tracks: [tune.sort, others.uniq.sort],
            tempos: song.tempos,
            meters: song.meters,
            dynamics: song.dynamics,
            keys: song.keys
          )
        end

        private

        T::Sig::WithoutRuntime.sig { params(oddity: Judging::Oddity, tune: Spans, others: Spans).void }
        def mend(oddity, tune:, others:)
          tick = oddity.tick
          case oddity.kind
          when :stranger, :stutter, :hiccup
            drop(tune, others) { |start, pitch| start == tick && same_name?(pitch, oddity) }
          when :burst
            drop(tune, others) { |start, _| in_burst?(start, tick) }
          when :hop
            settle(tune, others:, tick:)
          end
        end

        T::Sig::WithoutRuntime.sig {
          params(lines: Spans, blk: T.proc.params(start: Integer, pitch: Integer).returns(T::Boolean)).void
        }
        def drop(*lines, &blk)
          lines.each { |line| line.reject! { |start, _, pitch| blk.call(start, pitch) } }
        end

        # Every note is meant if the oddity has none of its own.
        T::Sig::WithoutRuntime.sig { params(pitch: Integer, oddity: Judging::Oddity).returns(T::Boolean) }
        def same_name?(pitch, oddity)
          odd = oddity.pitch
          odd.nil? || ((pitch + @witness.shift - odd) % OCTAVE).zero?
        end

        # The notes of a burst that are on a step stay.
        T::Sig::WithoutRuntime.sig { params(start: Integer, tick: Integer).returns(T::Boolean) }
        def in_burst?(start, tick)
          start.between?(tick + 1, tick + BURST) && (start % Sections::Reading::SIXTEENTH).positive?
        end

        # Moves a note of the tune to the octave of its neighbors, or gives it to the others.
        T::Sig::WithoutRuntime.sig { params(tune: Spans, others: Spans, tick: Integer).void }
        def settle(tune, others:, tick:)
          index = tune.index { |start, _, _| start == tick }
          return if index.nil? || index.zero?

          start, stop, pitch = T.must(tune[index])
          near = [tune[index - 1], tune[index + 1]].compact.map(&:last)
          moved = T.must(
            (-2..2).map { |by| pitch + OCTAVE * by }.min_by { |one| near.sum { |other| (one - other).abs } }
          )
          if near.all? { |other| (moved - other).abs <= NEAR }
            tune[index] = [start, stop, moved]
          else
            others << T.must(tune.delete_at(index))
          end
        end
      end
    end
  end
end
