# typed: strict
# frozen_string_literal: true

module Mertz
  module Tabs
    # A length that notation has a symbol for.
    class NoteValue < T::Struct
      extend T::Sig

      # In ticks.
      const :length, Integer

      # The name MusicXML uses.
      const :name, String

      # Flags on the stem, or beams when it is joined to others.
      const :flags, Integer, default: 0
      const :dotted, T::Boolean, default: false
      const :triplet, T::Boolean, default: false

      # Three notes in the time of two.
      NOTES_IN_TRIPLET = 3
      NOTES_REPLACED = 2

      BINARY = T.let(
        [
          new(length: 192, name: "whole"),
          new(length: 144, name: "half", dotted: true),
          new(length: 96, name: "half"),
          new(length: 72, name: "quarter", dotted: true),
          new(length: 48, name: "quarter"),
          new(length: 36, name: "eighth", flags: 1, dotted: true),
          new(length: 24, name: "eighth", flags: 1),
          new(length: 18, name: "16th", flags: 2, dotted: true),
          new(length: 12, name: "16th", flags: 2),
          new(length: 9, name: "32nd", flags: 3, dotted: true),
          new(length: 6, name: "32nd", flags: 3),
          new(length: 3, name: "64th", flags: 4)
        ].freeze,
        T::Array[NoteValue]
      )

      TRIPLETS = T.let(
        [
          new(length: 32, name: "quarter", triplet: true),
          new(length: 16, name: "eighth", flags: 1, triplet: true),
          new(length: 8, name: "16th", flags: 2, triplet: true),
          new(length: 4, name: "32nd", flags: 3, triplet: true)
        ].freeze,
        T::Array[NoteValue]
      )

      class << self
        extend T::Sig

        # Cuts a stretch into note values that can be written one after another. A
        # beat that is on the triplet grid is cut into triplets.
        sig do
          params(
            start: Integer,
            stop: Integer,
            grids: T::Hash[Integer, Integer]
          )
            .returns(T::Array[NoteValue])
        end
        def split(start, stop, grids:)
          values = T.let([], T::Array[NoteValue])
          while start < stop
            value = first_value(start, stop, grids:)
            values << value
            start += value.length
          end

          values
        end

        # The single value nearest to a length, for a tab that only hints at rhythm.
        sig { params(length: Integer).returns(NoteValue) }
        def nearest(length)
          exact = (BINARY + TRIPLETS).find { |value| value.length == length }
          exact || BINARY.find { |value| value.length <= length } || T.must(BINARY.last)
        end

        private

        sig do
          params(
            start: Integer,
            stop: Integer,
            grids: T::Hash[Integer, Integer]
          )
            .returns(NoteValue)
        end
        def first_value(start, stop, grids:)
          edge = [stop, (start / BEAT + 1) * BEAT].min
          whole_beat = (start % BEAT).zero? && edge - start == BEAT
          values = TRIPLETS
          if !triplet_beat?(start / BEAT, grids:) || whole_beat
            values = BINARY
            edge = [stop, next_triplet_beat(start, stop, grids:)].min
          end

          values.find { |value| value.length <= edge - start } ||
            leftover(edge - start, like: T.must(values.last))
        end

        sig { params(beat: Integer, grids: T::Hash[Integer, Integer]).returns(T::Boolean) }
        def triplet_beat?(beat, grids:) = grids[beat] == Songs::Midi::TRIPLET_GRID

        # Where the next beat on the triplet grid begins.
        sig do
          params(
            start: Integer,
            stop: Integer,
            grids: T::Hash[Integer, Integer]
          )
            .returns(Integer)
        end
        def next_triplet_beat(start, stop, grids:)
          beat = (start / BEAT + 1..stop / BEAT).find { |following|
            triplet_beat?(following, grids:)
          }
          beat ? beat * BEAT : stop
        end

        # Shorter than any symbol, so it borrows the shortest one.
        sig { params(length: Integer, like: NoteValue).returns(NoteValue) }
        def leftover(length, like:)
          new(length:, name: like.name, flags: like.flags, triplet: like.triplet)
        end
      end
    end
  end
end
