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

      sig { params(freedom: Float).void }
      def initialize(freedom: USUAL)
        @freedom = freedom
      end

      # The first track is the tune.
      sig { params(song: Midi::Song).returns(Midi::Song) }
      def call(song)
        return song if @freedom.zero?

        tune, others = song.tracks.map { |track| track.map { |start, stop, pitch| [start.to_i, stop.to_i, pitch] } }
        finish = song.notes.map { |_, stop, _| stop.ceil }.max || 0
        measures = Measure.count(song.meters, finish:)
        tune, spare = TuneLine.new(T.must(tune), freedom: @freedom).call
        tune = Motifs.new(tune, measures:, freedom: @freedom).call
        others = Accompaniment.new([*T.must(others), *spare], tune:, measures:, freedom: @freedom).call
        Midi::Song.new(
          tracks: [tune, others],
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
require_relative "smoothing/accompaniment"
