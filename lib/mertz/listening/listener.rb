# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    # Hears a recording with the model that hears it better, without being told what is playing in it.
    #
    # The recognizer hears any instrument, and what it is sure of is nearly always there. The model for pianos misses
    # less and hears lower, if the instrument is one that it can follow. So it hears a few seconds first. If the notes
    # that the recognizer is sure of are in what it hears, it gets the rest too, and has to pass once more with that. A
    # harpsichord fooled it for eight seconds. That it isn't a piano doesn't matter: it hears a guitar as well as that.
    class Listener
      extend T::Sig

      # Seconds that are tried first.
      TRIED = 8.0

      # The share of the sure notes that have to be there, and how close to them, in seconds.
      SHARED = 0.85
      CLOSE = 0.06

      # Seconds before the first of them, so that it is heard from its start.
      LEAD = 0.1

      # Fewer notes than this prove nothing.
      FEWEST = 8

      # How loud a note of the piano can be.
      LOUDEST = T.let(Piano::LOUDEST.to_f, Float)

      # Any model can be given in place of the usual ones. Without piano the recognizer hears everything.
      sig { params(recognizer: Recognizer, piano: T.nilable(Piano)).void }
      def initialize(recognizer: Recognizer.new, piano: nil)
        @recognizer = recognizer
        @piano = piano
      end

      # source is what Recording.load takes.
      sig { params(source: String, bpm: T.nilable(Float)).returns(Transcription) }
      def call(source, bpm: nil)
        return Transcription.of(source, bpm:, recognizer: @recognizer) unless @piano

        recording = Recording.load(source, rate: Piano::RATE)
        frames = @recognizer.frames(recording.halved)
        Transcription.new(frames, title: recording.title, bpm:, surer: surer(recording, sure: NoteFinder.find(frames)))
      end

      private

      # What the model for pianos hears, or nil if it doesn't hear enough of what is sure.
      sig { params(recording: Recording, sure: T::Array[HeardNote]).returns(T.nilable(T::Array[HeardNote])) }
      def surer(recording, sure:)
        from = busiest(sure)
        some = sure.select { |note| note.start.between?(from, from + TRIED) }
        return if some.size < FEWEST

        samples = recording.samples
        tried = heard(samples[(from * Piano::RATE).round, (TRIED * Piano::RATE).round] || [])
        return unless shared?(tried, sure: some, from:)

        all = heard(samples)
        all if shared?(all, sure:)
      end

      # Whether enough of what is sure is among the others. from is where those begin, in seconds.
      sig { params(others: T::Array[HeardNote], sure: T::Array[HeardNote], from: Float).returns(T::Boolean) }
      def shared?(others, sure:, from: 0.0)
        near = others.group_by(&:pitch)
        found = sure.count { |note|
          near.fetch(note.pitch, []).any? { |other| (other.start + from - note.start).abs <= CLOSE }
        }
        found >= SHARED * sure.size
      end

      # Where the seconds with the most notes begin.
      sig { params(sure: T::Array[HeardNote]).returns(Float) }
      def busiest(sure)
        starts = sure.map(&:start)
        first = starts.max_by { |from| starts.count { |start| start.between?(from, from + TRIED - LEAD) } } || 0.0
        [first - LEAD, 0.0].max
      end

      sig { params(samples: T::Array[Float]).returns(T::Array[HeardNote]) }
      def heard(samples)
        T.must(@piano).call(samples).map do |note|
          strength = note.velocity / LOUDEST
          HeardNote.new(pitch: note.pitch, start: note.start, stop: note.stop, attack: strength, loudness: strength)
        end
      end
    end
  end
end
