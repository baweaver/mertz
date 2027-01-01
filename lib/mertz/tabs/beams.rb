# typed: strict
# frozen_string_literal: true

module Mertz
  module Tabs
    # The rhythm of one beat, under the strings: a stem for each onset, and beams between them.
    class Beams
      extend T::Sig

      # Line weights.
      STEM = 0.7
      BEAM = 1.6

      # Half notes have shorter stems.
      HALF_NOTE_CUT = 7
      BEAM_GAP = 3

      # A beam that reaches no other note.
      STUB = 4
      DOT_SIZE = 10

      # A stem under one onset.
      class Stem < T::Struct
        const :x, Float
        const :value, NoteValue
      end

      # foot is where the stems end.
      T::Sig::WithoutRuntime.sig { params(stems: T::Array[Stem], foot: Float).void }
      def initialize(stems, foot:)
        @stems = stems
        @foot = foot
      end

      # Stems hang below the strings, joined by beams inside a beat.
      T::Sig::WithoutRuntime.sig { params(pen: Pen).void }
      def draw(pen)
        @stems.each_with_index do |stem, index|
          value = stem.value
          next if value.name == "whole"

          top = @foot + Page::STEM_LENGTH - (value.name == "half" ? HALF_NOTE_CUT : 0)
          pen.line(from: [stem.x, top], to: [stem.x, @foot], width: STEM)
          pen.text(".", x: stem.x + 2, y: @foot + 1, size: DOT_SIZE, style: :bold) if value.dotted
          (1..value.flags).each { |level|
            draw_beam(pen, index:, level:, y: @foot + (level - 1) * BEAM_GAP)
          }
        end

        return if @stems.none? { |stem| stem.value.triplet }

        middle = (T.must(@stems.first).x + T.must(@stems.last).x) / 2
        pen.text("3", x: middle, y: @foot - Page::SMALL_SIZE, size: Page::SMALL_SIZE, centered: true)
      end

      private

      # Joins a stem to the next one. A stem with no neighbor at this level gets a stub.
      T::Sig::WithoutRuntime.sig { params(pen: Pen, index: Integer, level: Integer, y: Float).void }
      def draw_beam(pen, index:, level:, y:)
        x = T.must(@stems[index]).x
        following = @stems[index + 1]
        previous = @stems[index - 1] if index.positive?
        if following && following.value.flags >= level
          pen.line(from: [x, y], to: [following.x, y], width: BEAM)
        elsif previous.nil? || previous.value.flags < level
          pen.line(from: [x, y], to: [previous ? x - STUB : x + STUB, y], width: BEAM)
        end
      end
    end
  end
end
