# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    # A recording written down: its notes, and the beats they fall on.
    class Transcription
      extend T::Sig

      # Ticks between places a note can go: sixteenths, or eighths in threes. Nobody
      # plays exactly in time, and a finer grid would write that down as rhythm.
      USUAL_GRIDS = T.let([12, 16].freeze, T::Array[Integer])

      # Sixteenths in threes and thirty-seconds, for beats too full for the others.
      FINE_GRIDS = T.let([8, 6].freeze, T::Array[Integer])

      # How much closer the second grid of a pair has to be to win.
      TRIPLET_ADVANTAGE = T.let(Songs::Midi::TRIPLET_ADVANTAGE, Float)
      SHORTEST = T.let(T.must(FINE_GRIDS.last), Integer)

      T::Sig::WithoutRuntime.sig { returns(String) }
      attr_reader :title

      T::Sig::WithoutRuntime.sig { returns(T::Array[HeardNote]) }
      attr_reader :notes

      T::Sig::WithoutRuntime.sig { returns(Float) }
      attr_reader :bpm

      # Whether the notes are from the model for pianos.
      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      attr_reader :surer

      # bpm helps when the beat comes out twice as fast or half as fast as it should.
      T::Sig::WithoutRuntime.sig do
        params(source: String, bpm: T.nilable(Float), recognizer: Recognizer).returns(Transcription)
      end
      def self.of(source, bpm: nil, recognizer: Recognizer.new)
        recording = Recording.load(source)
        new(recognizer.frames(recording), title: recording.title, bpm:)
      end

      # surer are the notes from a model that knows when each of them ends.
      T::Sig::WithoutRuntime.sig do
        params(frames: T::Array[Frame], title: String, bpm: T.nilable(Float), surer: T.nilable(T::Array[HeardNote]))
          .void
      end
      def initialize(frames, title:, bpm: nil, surer: nil)
        @title = title
        @surer = T.let(!surer.nil?, T::Boolean)
        @notes = T.let(surer || NoteFinder.find(frames), T::Array[HeardNote])
        raise Error, "#{title}: no notes heard" if @notes.empty?

        @phrased = T.let(Phrasing.new(@notes, frames:, sure: @surer).notes, T::Array[HeardNote])
        finder = BeatFinder.new(@notes, bpm:)
        @bpm = T.let(finder.bpm, Float)
        @beats = T.let(finder.beats, T::Array[Float])
      end

      # The notes on a grid of beats, in measures of the given meter. The first beat
      # with a note on it starts the first measure.
      T::Sig::WithoutRuntime.sig { params(beats: Integer, beat_type: Integer).returns(Songs::Midi::Song) }
      def song(beats: 4, beat_type: 4)
        first = T.must(@phrased.map { |note| beat_at(note.start) }.min).round
        starts = on_grid(@phrased.map { |note| tick_at(note.start, first:) }.uniq)
        track = @phrased.map do |note|
          start = starts.fetch(tick_at(note.start, first:))
          [start, [tick_at(note.stop, first:), start + SHORTEST].max, note.pitch]
        end

        Songs::Midi::Song.new(
          tracks: [track],
          tempos: [[0.0, bpm]],
          meters: [[0, beats, beat_type]],
          keys: [[0.0, key.signature]]
        )
      end

      # Each part at its own tempo and in its own meter, if the speed changes on the way, and otherwise nil.
      T::Sig::WithoutRuntime.sig { returns(T.nilable(Songs::Midi::Song)) }
      def by_section
        song = Sections::Performance.changing(notes)&.song
        # Which of them are the tune is only a guess, and one instrument plays them all.
        song&.with(tracks: [song.notes.sort])
      end

      # The key the notes suggest.
      T::Sig::WithoutRuntime.sig { returns(Theory::Key) }
      def key
        weights = Array.new(OCTAVE, 0.0)
        notes.each { |note| weights[note.pitch % OCTAVE] += note.length }
        Theory::Key.from_weights(weights)
      end

      private

      # Tick => the place on the grid it was meant for.
      T::Sig::WithoutRuntime.sig { params(ticks: T::Array[Float]).returns(T::Hash[Float, Integer]) }
      def on_grid(ticks)
        beats = ticks.group_by { |tick| (tick / BEAT).floor }.values
        beats.map { |inside| placed(inside) }.reduce({}, :merge)
      end

      # The usual grids are enough if they keep the notes of a beat apart.
      T::Sig::WithoutRuntime.sig { params(ticks: T::Array[Float]).returns(T::Hash[Float, Integer]) }
      def placed(ticks)
        usual, fine = [USUAL_GRIDS, FINE_GRIDS].map { |grids|
          tries = grids.map { |grid| snapped(ticks, grid:) }
          tries.select { |tried| tried.values.uniq.size == ticks.size }
        }
        closest(T.must(usual)) || closest(T.must(fine)) || snapped(ticks, grid: SHORTEST)
      end

      T::Sig::WithoutRuntime.sig { params(ticks: T::Array[Float], grid: Integer).returns(T::Hash[Float, Integer]) }
      def snapped(ticks, grid:) = ticks.to_h { |tick| [tick, (tick / grid).round * grid] }

      T::Sig::WithoutRuntime.sig do
        params(tries: T::Array[T::Hash[Float, Integer]])
          .returns(T.nilable(T::Hash[Float, Integer]))
      end
      def closest(tries)
        tries.reduce do |best, tried|
          distance(tried) < TRIPLET_ADVANTAGE * distance(best) ? tried : best
        end
      end

      # How far the notes had to move.
      T::Sig::WithoutRuntime.sig { params(placed: T::Hash[Float, Integer]).returns(Float) }
      def distance(placed) = placed.sum(0.0) { |tick, place| (tick - place).abs }

      T::Sig::WithoutRuntime.sig { params(time: Float, first: Integer).returns(Float) }
      def tick_at(time, first:) = [(beat_at(time) - first) * BEAT, 0.0].max

      # A moment counted in beats, going on at the nearest tempo past either end.
      T::Sig::WithoutRuntime.sig { params(time: Float).returns(Float) }
      def beat_at(time)
        return time * bpm / BeatFinder::SECONDS_IN_MINUTE if @beats.size < 2

        following = @beats.bsearch_index { |beat| beat > time } || @beats.size
        index = (following - 1).clamp(0, @beats.size - 2)
        start, stop = T.must(@beats[index]), T.must(@beats[index + 1])
        index + (time - start) / (stop - start)
      end
    end
  end
end
