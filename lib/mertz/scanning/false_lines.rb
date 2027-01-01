# typed: strict
# frozen_string_literal: true

module Mertz
  module Scanning
    # Finds barlines that aren't any, such as the wavy line before a rolled chord. What is on both sides of one fits into a
    # single bar.
    class FalseLines
      extend T::Sig

      # A line that begins or ends a part may stand in the middle of a bar.
      REAL = T.let(%w[barLine_repeat_start barLine_repeat_end barLine_double barLine_final].freeze, T::Array[String])

      # measures are those of one system.
      T::Sig::WithoutRuntime.sig { params(measures: T::Array[Measure]).void }
      def initialize(measures)
        @measures = measures
      end

      # Where on the page they are.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Float]) }
      def call
        filled = 0r
        @measures.each_cons(2).filter_map do |measure, following|
          filled += T.must(measure).finish
          wrong = fits?(filled, measure: T.must(measure), following: T.must(following))
          filled = 0r unless wrong
          T.must(measure).top.contents.bar.box.right if wrong
        end
      end

      private

      # Whether the next bar still belongs to what has been filled so far.
      T::Sig::WithoutRuntime.sig { params(filled: Rational, measure: Measure, following: Measure).returns(T::Boolean) }
      def fits?(filled, measure:, following:)
        length = measure.top.length
        return false if real?(measure) || filled.zero? || filled >= length

        filled + following.finish <= length
      end

      T::Sig::WithoutRuntime.sig { params(measure: Measure).returns(T::Boolean) }
      def real?(measure)
        measure.cells.values.any? { |cell| REAL.any? { |line| cell.line?(line, left: false) } }
      end
    end
  end
end
