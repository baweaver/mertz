# typed: strict
# frozen_string_literal: true

module Mertz
  module Scanning
    # An accidental changes the note on its right, and every later note on that line until the end of the bar.
    class Accidentals
      extend T::Sig

      SEMITONES = T.let(
        {"sharp" => 1, "flat" => -1, "natural" => 0, "dsharp" => 2, "dflat" => -2, "natsharp" => 1, "natflat" => -1}.freeze,
        T::Hash[String, Integer]
      )

      # The middle of a flat is higher than the note that it is for, by this many spaces.
      LOWER = T.let({"flat" => 0.46, "dflat" => 0.46, "natflat" => 0.46}.freeze, T::Hash[String, Float])

      # Spaces between an accidental and its note, across and down. Height says more than nearness.
      BEFORE = T.let((-0.5..5.0), T::Range[Float])
      LEVEL = 0.4
      HEIGHT = 3

      # A model that is this sure of something else is right.
      SURE = 0.97

      T::Sig::WithoutRuntime.sig { params(signs: T::Array[[Mark, Reading]], space: Float).void }
      def initialize(signs, space:)
        printed = signs.select { |_, reading| reading.family == "accid" && SEMITONES.key?(reading.kind) }
        @printed = T.let(printed.map { |mark, reading| [mark, reading.kind] }, T::Array[[Mark, String]])
        @space = space
      end

      # The same notes, with what the accidentals make of them.
      T::Sig::WithoutRuntime.sig { params(events: T::Array[Event]).returns(T::Array[Event]) }
      def apply(events)
        notes = events.select(&:note?)
        own = owners(notes)
        held = T.let({}, T::Hash[Integer, Integer])
        notes.each do |note|
          kind = own[note]
          held[note.key] = SEMITONES.fetch(kind) if kind
          semitones = held[note.key] or next
          note.alteration = semitones if note.reading.chances.alteration < SURE
        end

        events
      end

      private

      # Which accidental each note has, the closest first. Each is for one note.
      T::Sig::WithoutRuntime.sig { params(notes: T::Array[Event]).returns(T::Hash[Event, String]) }
      def owners(notes)
        pairs = @printed.product(notes).filter_map { |(mark, kind), note|
          distance = distance(mark, kind:, note:)
          [distance, mark, kind, note] if distance
        }
        taken = T.let({}.compare_by_identity, T::Hash[Mark, T::Boolean])
        pairs.sort_by(&:first).each_with_object({}.compare_by_identity) do |(_, mark, kind, note), found|
          next if taken[mark] || found.key?(note)

          taken[mark] = true
          found[note] = kind
        end
      end

      # Nil if it can't be for this note.
      T::Sig::WithoutRuntime.sig { params(mark: Mark, kind: String, note: Event).returns(T.nilable(Float)) }
      def distance(mark, kind:, note:)
        across = (note.mark.box.left - mark.box.right) / @space
        down = ((note.mark.y - mark.y) / @space - LOWER.fetch(kind, 0.0)).abs
        HEIGHT * down + [0.0, across].max if BEFORE.cover?(across) && down < LEVEL
      end
    end
  end
end
