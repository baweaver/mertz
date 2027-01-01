# typed: strict
# frozen_string_literal: true

module Mertz
  module Tabs
    # What goes where on a page: onsets in a measure, measures in a line of music, and words over it.
    class Page
      # An onset, how long until the next one, and where it goes in its measure.
      class Onset < T::Struct
        const :tick, Integer
        const :length, Integer
        const :places, T::Array[Guitar::Place]
        const :x, Float
      end

      # A measure with its onsets laid out. lead is where its time begins.
      class Box < T::Struct
        extend T::Sig

        const :measure, Songs::Measure
        const :onsets, T::Array[Onset]
        const :lead, Float
        const :width, Float
        const :rests, T::Array[Holding::Rest]

        # Where a moment of it is, between the onsets around it.
        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(Float) }
        def x_at(tick)
          places = [[measure.start, lead], *onsets.map { |onset| [onset.tick, onset.x] }, [measure.stop, width]]
          index = places.rindex { |at, _| at <= tick } || 0
          at, x = T.must(places[index])
          following, far = places[index + 1]
          return x if following.nil? || far.nil? || following == at

          x + (far - x) * (tick - at).fdiv(following - at)
        end

        # Where the first note from a moment on is.
        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(Float) }
        def note_x(tick) = onsets.find { |onset| onset.tick >= tick }&.x || lead
      end

      # Something to print above the strings. bpm comes with a note before it.
      class Word < T::Struct
        const :said, String
        const :x, Float
        const :size, Integer
        const :style, Symbol, default: :normal
        const :bpm, T.nilable(Integer)
      end

      # A line of music with each measure in its place, and the words in the two rows above it.
      class System < T::Struct
        extend T::Sig

        const :placed, T::Array[[Box, Float]]
        const :near, T::Array[Word]
        const :far, T::Array[Word]
        const :hairpins, T::Array[Hairpins::Part]

        # Its slurs, and how much higher all that is above the strings has to be for them.
        const :arcs, T::Array[Arcs::Arc]
        const :lift, Float
        const :scale, Float
        const :right, Float
        const :last, T::Boolean

        # The extra room that it needs.
        T::Sig::WithoutRuntime.sig { returns(Float) }
        def raised = lift + (far.any? ? TEMPO_ROW : 0.0)

        # From the strings to the row next to them, and to the one above that.
        T::Sig::WithoutRuntime.sig { returns(Float) }
        def near_row = lift + SMALL_SIZE - 1

        T::Sig::WithoutRuntime.sig { returns(Float) }
        def far_row = near_row + TEMPO_ROW

        # From the strings to the middle of its hairpins.
        T::Sig::WithoutRuntime.sig { returns(Float) }
        def hairpin_row = lift + (far.any? ? HAIRPIN_ROW + BESIDE_WORDS : HAIRPIN_ROW)
      end
    end
  end
end
