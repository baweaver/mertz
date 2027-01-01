# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    # Joins up what a player meant to sound together. A rolled chord becomes a chord
    # again, and notes ring on until they have faded or the music moves past them.
    #
    # The recognizer needs a clear sound to be sure of a note, so it gives up on a
    # ringing string long before a listener does, above all with reverb.
    class Phrasing
      extend T::Sig

      # In seconds. The notes of a rolled chord follow each other this closely, and the
      # whole roll takes no longer than this. Even fast melodies are slower.
      ROLL_GAP = 0.08
      LONGEST_ROLL = 0.15

      # A string has faded once it stays weaker than this for so many frames.
      FADED = 0.1
      PATIENCE = NoteFinder::PATIENCE

      # A line that moves by this many semitones or fewer is taken to stay on one
      # string, so the new note ends the old one.
      STEPWISE = 2

      # A chord of this many notes stops what rang before it.
      CHORD_SIZE = 3

      # sure says that the notes end where they are said to, so that only the rolled chords are left to do.
      T::Sig::WithoutRuntime.sig { params(notes: T::Array[HeardNote], frames: T::Array[Frame], sure: T::Boolean).void }
      def initialize(notes, frames:, sure: false)
        @sure = sure
        @notes = T.let(notes.sort_by(&:start), T::Array[HeardNote])
        @frames = frames
      end

      # The notes with new starts and stops, in order.
      T::Sig::WithoutRuntime.sig { returns(T::Array[HeardNote]) }
      def notes
        together = chords
        together.each_with_index.flat_map do |chord, index|
          later = together.drop(index + 1)
          chord.map do |note|
            HeardNote.new(
              pitch: note.pitch,
              start: T.must(chord.first).start,
              stop: @sure ? note.stop : end_of(note, later:),
              attack: note.attack,
              loudness: note.loudness
            )
          end
        end
      end

      private

      # Notes that were struck together or rolled. A string can't take part twice.
      T::Sig::WithoutRuntime.sig { returns(T::Array[T::Array[HeardNote]]) }
      def chords
        chords = T.let([], T::Array[T::Array[HeardNote]])
        @notes.each do |note|
          chord = chords.last
          if chord && joins?(note, chord:)
            chord << note
          else
            chords << [note]
          end
        end

        chords
      end

      T::Sig::WithoutRuntime.sig { params(note: HeardNote, chord: T::Array[HeardNote]).returns(T::Boolean) }
      def joins?(note, chord:)
        note.start -
          T.must(chord.last).start < ROLL_GAP &&
          note.start -
          T.must(chord.first).start <= LONGEST_ROLL &&
          chord.none? { |other| other.pitch == note.pitch }
      end

      # Never earlier than the recognizer heard it stop, unless it is struck again.
      T::Sig::WithoutRuntime.sig { params(note: HeardNote, later: T::Array[T::Array[HeardNote]]).returns(Float) }
      def end_of(note, later:)
        faded = faded_at(note)
        coming = later.take_while { |chord| T.must(chord.first).start < faded }
        again = coming.find { |chord| chord.any? { |other| other.pitch == note.pitch } }
        moved_on = coming.find { |chord| replaces?(chord, note:) }
        stops = [faded, moved_on && [T.must(moved_on.first).start, note.stop].max]
        stops << T.must(again.first).start if again
        T.must(stops.compact.min)
      end

      T::Sig::WithoutRuntime.sig { params(chord: T::Array[HeardNote], note: HeardNote).returns(T::Boolean) }
      def replaces?(chord, note:)
        chord.size >= CHORD_SIZE ||
          chord.any? { |other| (other.pitch - note.pitch).abs.between?(1, STEPWISE) }
      end

      # When the last trace of a note is gone.
      T::Sig::WithoutRuntime.sig { params(note: HeardNote).returns(Float) }
      def faded_at(note)
        key = note.pitch - Recognizer::LOWEST_PITCH
        first = (note.stop / BeatFinder::STEP).round
        silent = 0
        rest = @frames.drop(first).take_while { |frame|
          silent = T.must(frame.sounding[key]) < FADED ? silent + 1 : 0
          silent < PATIENCE
        }
        heard = T.must(rest[0, rest.size - silent.clamp(0, rest.size)])
        [note.stop, heard.last&.time || note.stop].max
      end
    end
  end
end
