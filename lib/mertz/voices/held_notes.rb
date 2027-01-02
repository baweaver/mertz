# typed: strict
# frozen_string_literal: true

module Mertz
  module Voices
    # Keeps chords out of a tune that are struck while one of its notes is held.
    #
    # In Grieg's "Solveig's Song" the piano strikes a full chord above her while she holds a note, and in his
    # "Remembrances" the same hand strikes chords under a note that it holds. The line that moves most like a voice goes
    # through both, because nothing else moves there. But we still hear the note that is held.
    class HeldNotes
      extend T::Sig

      # The notes of a full chord. If two were enough, three times as many notes that are sung would go too.
      FULL = 3

      # So many different pitches on top of the chords under one note are a tune that goes on there, as they are in a
      # measure for Arranging::Solo::Division. Fewer are a chord that repeats. The last of them may come when the note is
      # about to end, as in the answer to the third bell of Rachmaninoff's Prelude in C sharp minor.
      LINE = 3

      # In ticks: how long two notes may sound together when one follows the other.
      LOOSE = 6

      # In ticks: how much longer a note has to be held under a chord. On a piano, the tune often goes on in chords
      # while a lower voice ends.
      HELD = BEAT

      # notes come in order of time.
      T::Sig::WithoutRuntime.sig { params(notes: T::Array[Span]).void }
      def initialize(notes)
        @notes = notes
        @struck = T.let(notes.group_by { |start, stop, _| [start, stop] }, T::Hash[[Integer, Integer], T::Array[Span]])
      end

      # The places of a tune without those of the chords. They come in order of time.
      T::Sig::WithoutRuntime.sig { params(places: T::Array[Integer]).returns(T::Array[Integer]) }
      def without_chords(places)
        held = T.let([], T::Array[Span])
        # Each place, and the held note that it accompanies, if there is one.
        over = places.to_h do |place|
          note = @notes.fetch(place)
          held.select! { |_, stop, _| stop > note.first + LOOSE }
          longer = held.find { |one| accompanies?(note, one) }
          held << note unless longer
          [place, longer]
        end

        singing = over.keys.group_by { |place| over[place] }.select { |note, under|
          note.nil? || line?([*under, *ending(note, places: over.keys - under)])
        }
        singing.values.flatten.sort
      end

      private

      # The chords over a held note that are struck too shortly before its end to accompany it.
      T::Sig::WithoutRuntime.sig { params(held: Span, places: T::Array[Integer]).returns(T::Array[Integer]) }
      def ending(held, places:)
        _, stop, = held
        places.select { |place|
          start, = note = @notes.fetch(place)
          start.between?(stop - HELD, stop - LOOSE) && chord_over?(note, held)
        }
      end

      # Whether the chords under one note go somewhere themselves.
      T::Sig::WithoutRuntime.sig { params(places: T::Array[Integer]).returns(T::Boolean) }
      def line?(places) = places.map { |place| @notes.fetch(place).last }.uniq.size >= LINE

      # Whether a note belongs to a chord that is over before the held one is, or that lies above it as a whole.
      T::Sig::WithoutRuntime.sig { params(note: Span, held: Span).returns(T::Boolean) }
      def accompanies?(note, held)
        start, stop, pitch = note
        chord = @struck.fetch([start, stop])
        return chord.size >= FULL && stop <= held[1] + LOOSE if pitch <= held.last

        held[1] - start >= HELD && chord_over?(note, held)
      end

      T::Sig::WithoutRuntime.sig { params(note: Span, held: Span).returns(T::Boolean) }
      def chord_over?(note, held)
        start, stop, = note
        @struck.fetch([start, stop]).count { |_, _, other| other > held.last } >= FULL
      end
    end
  end
end
