# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    # Turns a song into something for a guitar to say. freedom is how far it may go, from 0,
    # true to the song, to 1, true to the guitar.
    #
    # It weighs what Musicality asks about, and what it costs to leave the song: for each note of
    # the tune its octave, and for each measure what accompanies it. Both are solved for the
    # whole song at once, so that a choice in one measure suits the next.
    class Smoothing
      extend T::Sig

      Spans = T.type_alias { T::Array[Span] }

      # Mostly for the guitar.
      USUAL = 0.8

      # A piece that may ask this much of the hands gets fuller chords. To leave them out would make
      # it easier than it deserves.
      DEMANDING = 5.5

      sig { params(freedom: Float).void }
      def initialize(freedom: USUAL)
        @freedom = freedom
      end

      # The first track is the tune.
      sig { params(song: Midi::Song).returns(Midi::Song) }
      def call(song)
        return song if @freedom.zero?

        tune, others = whole(song.tracks)
        finish = song.notes.map { |_, stop, _| stop.ceil }.max || 0
        measures = Measure.count(song.meters, finish:)
        tune, spare = TuneLine.new(T.must(tune), freedom: @freedom, measures:).call
        tune = Motifs.new(tune, measures:, freedom: @freedom).call
        others = accompany([*T.must(others), *spare], tune:, measures:, song:)
        with_tracks(song, [tune, others])
      end

      private

      sig { params(notes: Spans, tune: Spans, measures: T::Array[Measure], song: Midi::Song).returns(Spans) }
      def accompany(notes, tune:, measures:, song:)
        character = Character.new(song, written: false)
        full = Demand.new(song).ceiling >= DEMANDING
        Accompaniment.new(notes, tune:, measures:, freedom: @freedom, character:, full:).call
      end

      # Ticks as whole numbers.
      sig { params(tracks: T::Array[T::Array[[Midi::Tick, Midi::Tick, Integer]]]).returns(T::Array[Spans]) }
      def whole(tracks) = tracks.map { |track| track.map { |start, stop, pitch| [start.to_i, stop.to_i, pitch] } }

      sig { params(song: Midi::Song, tracks: T::Array[Spans]).returns(Midi::Song) }
      def with_tracks(song, tracks)
        Midi::Song.new(
          tracks:,
          tempos: song.tempos,
          meters: song.meters,
          dynamics: song.dynamics,
          words: song.words,
          keys: song.keys
        )
      end
    end
  end
end

require_relative "smoothing/tune_line"
require_relative "smoothing/motifs"
require_relative "smoothing/voice_leading"
require_relative "smoothing/accompaniment"
