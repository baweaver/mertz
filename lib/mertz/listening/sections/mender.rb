# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Sections
      # Mends a song where a tab of it sounds wrong, going back to the recording for what is
      # missing. It never makes a note up.
      class Mender
        extend T::Sig

        Spans = T.type_alias { T::Array[Arranging::Span] }

        # Ticks after the start of a sudden burst in which its notes go.
        BURST = 24

        # Semitones from the notes around it that a note of the tune may be.
        NEAR = 7

        # The faintest start and sound to put into dead space.
        FAINT = 0.14
        FAINT_SOUND = 0.18

        # After so many rounds hardly anything changes.
        ROUNDS = 2

        # The song of a recording, mended until a tab of it sounds right, and then adapted as freely
        # as freedom says.
        sig { params(reading: Reading, title: String, freedom: Float).returns(Arranging::Midi::Song) }
        def self.song_of(reading, title:, freedom: 0.0)
          first = reading.song(smooth: freedom)
          # A few notes more or less don't change the key.
          tuning, transpose = Arranging::Solo::Reducer.new(first, title:, tune: :voice).setting
          mended = ROUNDS.times.reduce(first) do |song, _|
            tab = Arranging::Solo::Reducer.new(song, title:, tune: :voice).call(tuning:, transpose:)
            witness = Witness.for(reading, tab:)
            new(reading, witness:).call(song, oddities: Arranging::Oddities.in(tab, witness:))
          end

          Arranging::Smoothing.new(freedom:).call(mended)
        end

        sig { params(reading: Reading, witness: Witness).void }
        def initialize(reading, witness:)
          @ear = T.let(reading.ear, Ear)
          @grid = T.let(reading.grid, Grid)
          @witness = witness
        end

        sig do
          params(song: Arranging::Midi::Song, oddities: T::Array[Arranging::Oddity])
            .returns(Arranging::Midi::Song)
        end
        def call(song, oddities:)
          tune, others = song.tracks.map { |track| track.map { |start, stop, pitch| [start.to_i, stop.to_i, pitch] } }
          tune, others = T.must(tune), T.must(others)
          oddities.each { |oddity| mend(oddity, tune:, others:) }
          Arranging::Midi::Song.new(
            tracks: [tune.sort, others.uniq.sort],
            tempos: song.tempos,
            meters: song.meters,
            dynamics: song.dynamics,
            keys: song.keys
          )
        end

        private

        sig { params(oddity: Arranging::Oddity, tune: Spans, others: Spans).void }
        def mend(oddity, tune:, others:)
          tick = oddity.tick
          case oddity.kind
          when :stranger, :stutter, :hiccup
            drop(tune, others) { |start, pitch| start == tick && same_name?(pitch, oddity) }
          when :burst
            drop(tune, others) { |start, _| in_burst?(start, tick) }
          when :hop
            settle(tune, others:, tick:)
          when :dead_space
            others.concat(heard_between(tick, oddity.stop))
          end
        end

        sig { params(lines: Spans, blk: T.proc.params(start: Integer, pitch: Integer).returns(T::Boolean)).void }
        def drop(*lines, &blk)
          lines.each { |line| line.reject! { |start, _, pitch| blk.call(start, pitch) } }
        end

        # Every note is meant if the oddity has none of its own.
        sig { params(pitch: Integer, oddity: Arranging::Oddity).returns(T::Boolean) }
        def same_name?(pitch, oddity)
          odd = oddity.pitch
          odd.nil? || ((pitch + @witness.shift - odd) % OCTAVE).zero?
        end

        # The notes of a burst that are on a step stay.
        sig { params(start: Integer, tick: Integer).returns(T::Boolean) }
        def in_burst?(start, tick)
          start.between?(tick + 1, tick + BURST) && (start % Reading::SIXTEENTH).positive?
        end

        # Moves a note of the tune to the octave of its neighbors, or gives it to the others.
        sig { params(tune: Spans, others: Spans, tick: Integer).void }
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

        # The strongest note on each step at which the recording starts something.
        sig { params(from: Integer, to: Integer).returns(Spans) }
        def heard_between(from, to)
          @grid.steps_between(from, to).filter_map do |step|
            row = @ear.row_at(@grid.time_of(step))
            next if @witness.starts.none? { |start| (start - row).abs <= Witness::APART + 1 }

            pitch = T.must(Ear::PITCHES.max_by { |one| @ear.struck(one, row:) * @ear.loudness(one, row:) })
            next if @ear.struck(pitch, row:) < FAINT || @ear.loudness(pitch, row:) < FAINT_SOUND

            start = @grid.tick_of(step)
            [start, [start + Arranging::EIGHTH, to].min, pitch]
          end
        end
      end
    end
  end
end
