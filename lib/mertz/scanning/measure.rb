# typed: strict
# frozen_string_literal: true

module Mertz
  module Scanning
    # One bar of one staff, with everything that was found out about it.
    class Cell < T::Struct
      extend T::Sig

      const :staff, Staff
      const :contents, Contents
      const :voices, Voices
      prop :meter, T::Array[Integer]

      # The endings that begin in it, by number, and whether one stops.
      const :endings, T::Array[String]
      const :ending_stops, T::Boolean

      # Quarter notes that a bar has in its meter.
      T::Sig::WithoutRuntime.sig { returns(Rational) }
      def length = Setting.new(meter:).length

      # What is at a side of it, such as the start of a repeat.
      T::Sig::WithoutRuntime.sig { params(line: String, left: T::Boolean).returns(T::Boolean) }
      def line?(line, left:)
        contents.of("barLine").any? { |mark, reading| reading.name == line && (mark.x < contents.bar.x) == left }
      end
    end

    # The same bar on every staff, by the staff's place in the system.
    class Measure < T::Struct
      extend T::Sig

      REPEAT_START = "barLine_repeat_start"
      REPEAT_END = "barLine_repeat_end"

      # A bar before one of these may be short, since the upbeat has the rest of it.
      ENDS = T.let([REPEAT_END, "barLine_final"].freeze, T::Array[String])

      const :cells, T::Hash[Integer, Cell]
      const :first, T::Boolean

      # Whether the repeat sign at its end is only the end of the piece.
      prop :last, T::Boolean, default: false

      T::Sig::WithoutRuntime.sig { returns(Cell) }
      def top = T.must(cells[T.must(cells.keys.min)])

      # Quarter notes to the end of its last note.
      T::Sig::WithoutRuntime.sig { returns(Rational) }
      def finish = T.must(cells.values.map { |cell| cell.voices.finish }.max)

      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def repeat_starts? = cells.values.any? { |cell| cell.line?(REPEAT_START, left: true) }

      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def repeat_ends? = !last && cells.values.any? { |cell| cell.line?(REPEAT_END, left: false) }

      # Quarter notes that it lasts, which is what most of its staves say. An upbeat is short, and so is the last bar of
      # a part that began with one.
      T::Sig::WithoutRuntime.sig { returns(Rational) }
      def length
        @length ||= T.let(
          begin
            lasting = cells.values.map { |cell|
              short? && cell.voices.finish.positive? ? cell.voices.finish : [cell.voices.finish, cell.length].max
            }
            T.must(lasting.tally.max_by { |length, count| [count, length == top.length ? 1 : 0, -length] }).first
          end,
          T.nilable(Rational)
        )
      end

      private

      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def short? = first &&
        top.contents.any?("meterSig") ||
        cells.values.any? { |cell| ENDS.any? { |line| cell.line?(line, left: false) } }
    end
  end
end
