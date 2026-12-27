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

      # Nothing is rewritten unless somebody asks. What it makes
      # sounded much worse than what was played.
      USUAL = 0.0

      sig { params(freedom: Float).void }
      def initialize(freedom:)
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
        others = [*T.must(others), *spare].sort
        ideas = Ideas.new(tune, others:, measures:, freedom: @freedom).call
        others = accompany(others + left_over(tune, ideas), tune: ideas, measures:, song:)
        tune = ideas
        with_tracks(song, [tune, others])
      end

      private

      sig { params(notes: Spans, tune: Spans, measures: T::Array[Measure], song: Midi::Song).returns(Spans) }
      def accompany(notes, tune:, measures:, song:)
        character = Character.new(song, written: false)
        lines = InnerLines.new(notes.sort, count: Demand.new(song).lines, measures:).call
        heard = whole([song.notes]).flatten(1).sort
        Accompaniment.new(notes.sort, tune:, measures:, freedom: @freedom, character:, lines:, heard:).call
      end

      # Notes of the tune that no idea has are for the others.
      sig { params(tune: Spans, ideas: Spans).returns(Spans) }
      def left_over(tune, ideas)
        taken = ideas.to_set { |start, _, pitch| [start, pitch % OCTAVE] }
        tune.reject { |start, _, pitch| taken.include?([start, pitch % OCTAVE]) }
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
require_relative "smoothing/ideas"
require_relative "smoothing/figures"
require_relative "smoothing/voice_leading"
require_relative "smoothing/accompaniment"
