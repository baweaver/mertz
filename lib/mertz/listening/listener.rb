# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    # Hears a recording with the model that hears it better, without being told what is playing in it.
    #
    # The recognizer hears any instrument, and what it is sure of is nearly always there. The model for pianos misses
    # less and hears lower, if the instrument is one that it can follow. So it hears a few seconds first. If the notes
    # that the recognizer is sure of are in what it hears, it gets the rest too, and has to pass once more with that. A
    # harpsichord fooled it for a few seconds. That it isn't a piano doesn't matter: it hears a guitar as well as that.
    class Listener
      extend T::Sig

      # The model listens to so many seconds at a time. Close to their ends it hasn't heard a note begin or go on.
      STRETCH = T.let(Piano::STRETCH.to_f, Float)
      EDGE = 0.5

      # The share of the sure notes that have to be there, and how close to them, in seconds.
      SHARED = 0.85
      CLOSE = 0.06

      # Fewer notes than this prove nothing.
      FEWEST = 8

      # How loud a note of the piano can be.
      LOUDEST = T.let(Piano::LOUDEST.to_f, Float)

      # Any model can be given in place of the usual ones. Without piano the recognizer hears everything.
      T::Sig::WithoutRuntime.sig { params(recognizer: Recognizer, piano: T.nilable(Piano)).void }
      def initialize(recognizer: Recognizer.new, piano: nil)
        @recognizer = recognizer
        @piano = piano
      end

      # source is what Recording.load takes.
      T::Sig::WithoutRuntime.sig { params(source: String, bpm: T.nilable(Float)).returns(Transcription) }
      def call(source, bpm: nil)
        piano = @piano or return Transcription.of(source, bpm:, recognizer: @recognizer)

        recording = Recording.load(source, rate: Piano::RATE)
        frames = @recognizer.frames(recording.halved)
        Transcription.new(
          frames,
          title: recording.title,
          bpm:,
          surer: surer(piano, recording.samples, sure: NoteFinder.find(frames))
        )
      end

      private

      # What the model for pianos hears, or nil if it doesn't hear enough of what is sure. What it tried isn't heard again.
      T::Sig::WithoutRuntime.sig {
        params(piano: Piano, samples: T::Array[Float], sure: T::Array[HeardNote]).returns(
          T.nilable(T::Array[HeardNote])
        )
      }
      def surer(piano, samples, sure:)
        time = piano.times(samples).max_by { |start| within(sure, start).size } || 0.0
        some = within(sure, time)
        return if some.size < FEWEST || !shared?(heard(piano.try(samples, time:)), sure: some)

        all = heard(piano.call(samples))
        all if shared?(all, sure:)
      end

      # The notes that the model can hear when it starts to listen at a time.
      T::Sig::WithoutRuntime.sig { params(sure: T::Array[HeardNote], time: Float).returns(T::Array[HeardNote]) }
      def within(sure, time)
        sure.select { |note| note.start.between?(time + EDGE, time + STRETCH - EDGE) }
      end

      # Whether enough of what is sure is among the others.
      T::Sig::WithoutRuntime.sig { params(others: T::Array[HeardNote], sure: T::Array[HeardNote]).returns(T::Boolean) }
      def shared?(others, sure:)
        near = others.group_by(&:pitch)
        found = sure.count { |note|
          near.fetch(note.pitch, []).any? { |other| (other.start - note.start).abs <= CLOSE }
        }
        found >= SHARED * sure.size
      end

      T::Sig::WithoutRuntime.sig { params(notes: T::Array[Piano::Note]).returns(T::Array[HeardNote]) }
      def heard(notes)
        notes.map do |note|
          strength = note.velocity / LOUDEST
          HeardNote.new(pitch: note.pitch, start: note.start, stop: note.stop, attack: strength, loudness: strength)
        end
      end
    end
  end
end
