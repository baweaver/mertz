# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    # A note in a recording. start and stop are in seconds. attack is how strongly it
    # was struck and loudness how strongly it sounded after that, both from 0 to 1.
    class HeardNote < T::Struct
      extend T::Sig

      const :pitch, Integer
      const :start, Float
      const :stop, Float
      const :attack, Float
      const :loudness, Float

      T::Sig::WithoutRuntime.sig { returns(Float) }
      def length = stop - start
    end

    # Picks the notes out of what the recognizer heard. A note starts where its onset
    # peaks, and lasts until it falls quiet or is struck again.
    #
    # The limits were fitted to recordings of nine pieces from the corpus and checked
    # on eight others, then set a little lower for players who are softer than a
    # synthesizer.
    class NoteFinder
      extend T::Sig

      # What a guitar can play, with the sixth string down to D.
      PITCHES = T.let(38..88, T::Range[Integer])

      # How strong an onset has to be. A string that is already ringing wavers, so it
      # takes more to show that it was struck again.
      ONSET = 0.5
      ONSET_WHILE_RINGING = 0.75

      # A note sounds until it gets weaker than this for so many frames in a row.
      QUIET = 0.3
      PATIENCE = 11

      # Frames after a note ends in which it still counts as ringing.
      RINGING = 4

      # The softest note to believe, going by its first tenth of a second.
      FAINTEST = 0.35
      FIRST_FRAMES = 9

      # In seconds. Anything shorter is a click or a squeak.
      SHORTEST = 0.07

      # Two notes this close together, in seconds, were struck together.
      TOGETHER = 0.05

      # Semitones from a note up to its overtones, which can sound like notes. One that
      # is fainter than this share of the note below, and starts more weakly, is taken
      # for an overtone.
      OVERTONES = T.let([12, 19, 24, 28, 31].freeze, T::Array[Integer])
      OVERTONE_SHARE = 0.8

      T::Sig::WithoutRuntime.sig { params(frames: T::Array[Frame]).returns(T::Array[HeardNote]) }
      def self.find(frames) = new(frames).notes

      T::Sig::WithoutRuntime.sig { params(frames: T::Array[Frame]).void }
      def initialize(frames)
        @frames = frames
      end

      # In the order they were struck.
      T::Sig::WithoutRuntime.sig { returns(T::Array[HeardNote]) }
      def notes
        found = PITCHES.flat_map { |pitch| notes_at(pitch) }
        found = found.select { |note| note.length >= SHORTEST && note.loudness >= FAINTEST }
        found = found.sort_by { |note| [note.start, note.pitch] }
        found.reject { |note| overtone?(note, among: found) }
      end

      private

      T::Sig::WithoutRuntime.sig { params(pitch: Integer).returns(T::Array[HeardNote]) }
      def notes_at(pitch)
        key = pitch - Recognizer::LOWEST_PITCH
        onsets = @frames.map { |frame| T.must(frame.onsets[key]) }
        sounding = @frames.map { |frame| T.must(frame.sounding[key]) }
        starts = starts_in(onsets, sounding:)
        starts.zip(starts.drop(1)).map do |start, following|
          stop = [end_of_note(sounding, from: start), following].compact.min
          first = T.must(sounding[start, FIRST_FRAMES])
          HeardNote.new(
            pitch:,
            start: T.must(@frames[start]).time,
            stop: T.must(@frames[T.must(stop)]).time,
            attack: T.must(onsets[start]),
            loudness: first.sum(0.0) / first.size
          )
        end
      end

      # The frames in which this pitch is struck.
      T::Sig::WithoutRuntime.sig do
        params(onsets: T::Array[Float], sounding: T::Array[Float]).returns(T::Array[Integer])
      end
      def starts_in(onsets, sounding:)
        ringing_until = -RINGING - 1
        peaks(onsets).select do |peak|
          ringing = peak - ringing_until <= RINGING
          struck = T.must(onsets[peak]) >= (ringing ? ONSET_WHILE_RINGING : ONSET)
          ringing_until = end_of_note(sounding, from: peak) if struck
          struck
        end
      end

      # Where the onsets are at their strongest. A recording can start or end on a note,
      # so there is silence on either side of it.
      T::Sig::WithoutRuntime.sig { params(onsets: T::Array[Float]).returns(T::Array[Integer]) }
      def peaks(onsets)
        before = [0.0, *onsets]
        after = [*onsets.drop(1), 0.0]
        onsets.each_index.select do |index|
          here = T.must(onsets[index])
          here >= ONSET && here > T.must(before[index]) && here >= T.must(after[index])
        end
      end

      # The last frame in which a note still sounds.
      T::Sig::WithoutRuntime.sig { params(sounding: T::Array[Float], from: Integer).returns(Integer) }
      def end_of_note(sounding, from:)
        last = from
        (from + 1...sounding.size).each do |index|
          last = index if T.must(sounding[index]) >= QUIET
          break if index - last >= PATIENCE
        end

        last
      end

      T::Sig::WithoutRuntime.sig { params(note: HeardNote, among: T::Array[HeardNote]).returns(T::Boolean) }
      def overtone?(note, among:)
        among.any? do |other|
          OVERTONES.include?(note.pitch - other.pitch) &&
            (note.start - other.start).abs < TOGETHER &&
            note.loudness < OVERTONE_SHARE *
            other.loudness &&
            note.attack < other.attack
        end
      end
    end
  end
end
