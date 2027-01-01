# typed: strict
# frozen_string_literal: true

module Mertz
  module Scanning
    # The voices of a bar: which notes follow each other, and which are struck together.
    class Voices
      extend T::Sig

      # Spaces between two notes of a chord.
      CHORD = 1.5

      # A voice that is this much longer than its bar isn't only a note too long. With triplets it has to come this close,
      # as a part of the bar, and there have to be this many of them.
      FULL = T.let(9 / 8r, Rational)
      NEARLY = 8
      FEWEST = 6

      # A model that is this sure when the notes start, on average, has counted them right.
      SURE = 0.93

      # The first note of each chord and every rest, by voice.
      T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, T::Array[Event]]) }
      attr_reader :lines

      # shared says that the staff is one of several that somebody plays, so that voices may cross over between them.
      T::Sig::WithoutRuntime.sig { params(events: T::Array[Event], space: Float, shared: T::Boolean).void }
      def initialize(events, space:, shared:)
        @space = space
        @shared = shared
        @lines = T.let(
          events.sort_by(&:x).group_by { |event| event.reading.voice }.transform_values { |line| chords(line) },
          T::Hash[Integer, T::Array[Event]]
        )
      end

      # Gives every note its start in a bar of this many quarter notes.
      T::Sig::WithoutRuntime.sig { params(length: Rational).void }
      def place(length)
        rhythms(length).each do |voice, rhythm|
          lines.fetch(voice).zip(rhythm.starts, rhythm.tuplets) do |event, start, tuplet|
            event.chord.each { |note| note.start, note.tuplet = T.must(start), tuplet }
          end
        end
      end

      # How well each voice fits into a bar of this many quarter notes.
      T::Sig::WithoutRuntime.sig { params(length: Rational).returns(T::Array[Float]) }
      def fit(length) = rhythms(length).values.map(&:total)

      # Quarter notes to the end of the last note.
      T::Sig::WithoutRuntime.sig { returns(Rational) }
      def finish = lines.values.flatten.map(&:finish).max || 0r

      private

      # A note of a chord goes with the nearest note that isn't one.
      T::Sig::WithoutRuntime.sig { params(line: T::Array[Event]).returns(T::Array[Event]) }
      def chords(line)
        members, others = line.partition { |event| event.note? && event.reading.chord }
        firsts = others.select(&:note?)
        alone = members.reject do |member|
          first = firsts.min_by { |one| (one.x - member.x).abs }
          first.members << member if first && (first.x - member.x).abs <= CHORD * @space
        end

        (others + alone).sort_by(&:x)
      end

      T::Sig::WithoutRuntime.sig { params(length: Rational).returns(T::Hash[Integer, Rhythm::Result]) }
      def rhythms(length)
        lines.transform_values do |line|
          Rhythm.new(line, length:, alone: lines.one? && !@shared, triplets: triplets(line, length:)).call
        end
      end

      # After the first few, nobody prints the 3 or the 6 over fast notes any more. If a voice is too long for its bar, and
      # would nearly fit with all its notes of one kind as triplets, that is what they are. This is the length of that kind.
      T::Sig::WithoutRuntime.sig { params(line: T::Array[Event], length: Rational).returns(T.nilable(Rational)) }
      def triplets(line, length:)
        plain = line.sum(0r) { |event| event.length(nil) }
        return if plain <= length * FULL || line.sum { |event| event.reading.chances.start } / line.size >= SURE

        kinds = line.map { |event| event.length(nil) }.tally.select { |kind, count| kind < 1 && count >= FEWEST }
        kinds.keys.find { |kind| (plain - kinds.fetch(kind) * kind / 3 - length).abs <= length / NEARLY }
      end
    end
  end
end
