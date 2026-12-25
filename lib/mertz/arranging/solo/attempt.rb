# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Solo
      # What stays the same in every attempt.
      class Piece < T::Struct
        extend T::Sig

        const :song, Midi::Song
        const :title, String
        const :pickup, Float
        const :voices, Voices
        const :measures, T::Array[Measure]

        sig { params(song: Midi::Song, title: String, tune: Symbol, pickup: Float).returns(Piece) }
        def self.of(song, title:, tune:, pickup:)
          voices = Voices.new(song, kind: tune)
          finish = [*voices.sung, *voices.played].map(&:stop).max || 0
          measures = Measure.count(song.meters, finish:, pickup: (pickup * BEAT).round)
          new(song:, title:, pickup:, voices:, measures:)
        end
      end

      # A tune in one key and tuning, at any fullness.
      class Attempt
        extend T::Sig

        sig do
          params(piece: Piece, tuning: String, shift: Integer, down: Integer)
            .void
        end
        def initialize(piece, tuning:, shift:, down: 0)
          @piece = piece
          @tuning = tuning
          @shift = shift
          @lowest = T.let(T.must(Fretboard.parse_tuning(tuning).first), Integer)
          @changes = T.let(octaves(down:), T::Array[Octaves::Change])
          @tune = T.let(moved(piece.voices.tune), Line)
          @support = T.let(support, Support)
        end

        # The same an octave down.
        sig { returns(Attempt) }
        def lower = Attempt.new(@piece, tuning: @tuning, shift: @shift, down: 1)

        sig { returns(Integer) }
        def lowest_sung = @tune.map(&:pitch).min || 0

        # most is how many notes go between at once, and worth is from 1 down.
        sig { params(most: Integer, worth: Float).returns(Tab) }
        def tab(most:, worth:)
          lead = @tune.to_h { |note| [note.start, note.pitch] }
          sung = lead.to_a.to_set
          soft = prices(most:, worth:).reject { |strike, _| sung.include?(strike) }
          Converter
            .new(song_of(most:), title: @piece.title, pickup: @piece.pickup, octaves: false)
            .tab(
              tuning: @tuning,
              constraints: Constraints.new(held: sung, tune: sung, soft:),
              markings: Markings.new(lead:, cues: @piece.song.cues)
            )
        end

        private

        sig { params(down: Integer).returns(T::Array[Octaves::Change]) }
        def octaves(down:)
          measures = @piece.measures
          found = Octaves.new(@piece.voices, measures:, shift: @shift, lowest: @lowest).changes
          found.map { |tick, octave| [tick, octave - down] }
        end

        sig { returns(Support) }
        def support
          played = moved(@piece.voices.played)
          Support.new(@tune, played:, measures: @piece.measures, shift: @shift, lowest: @lowest)
        end

        sig { params(line: Line).returns(Line) }
        def moved(line)
          line.map do |note|
            change = @changes.reverse_each.find { |tick, _| tick <= note.start }
            note.up(@shift + OCTAVE * T.must(change).last)
          end
        end

        sig { params(most: Integer).returns(Midi::Song) }
        def song_of(most:)
          notes = [*@tune, *@support.bass, *@support.inner(most:).map(&:first)].map(&:span)
          key = Arranging.transposed_key(T.must(@piece.song.keys.first).last, by: @shift)
          Midi::Song.new(
            tracks: [notes.uniq { |start, _, pitch| [start, pitch] }.sort],
            tempos: @piece.song.tempos,
            meters: @piece.song.meters,
            keys: [[0.0, key]]
          )
        end

        sig { params(most: Integer, worth: Float).returns(T::Hash[Strike, Integer]) }
        def prices(most:, worth:)
          inner = @support.inner(most:).to_h { |note, price|
            [[note.start, note.pitch], (price * worth).round]
          }
          bass = @support.bass.to_h { |note| [[note.start, note.pitch], Support::BASS_PRICE] }
          inner.merge(bass)
        end
      end
    end
  end
end
