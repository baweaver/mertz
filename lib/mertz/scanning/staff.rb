# typed: strict
# frozen_string_literal: true

module Mertz
  module Scanning
    # Five lines on a page, with the bars on them.
    class Staff < T::Struct
      extend T::Sig

      # Pixels from one line to the next.
      const :space, Float
      const :top, Float
      const :bottom, Float
      prop :left, Float
      prop :right, Float
      prop :bars, T::Array[Mark]

      # The staves that are played together with it, and its place among them from the top.
      prop :system, Integer, default: 0
      prop :place, Integer, default: 0

      # Whether a brace joins it to the one below, so that one player has both.
      prop :braced, T::Boolean, default: false

      # Whether it is one of several that one player has.
      prop :shared, T::Boolean, default: false

      T::Sig::WithoutRuntime.sig { returns(Float) }
      def middle = (top + bottom) / 2

      # Whether something is between its outer lines, or that many spaces from them.
      T::Sig::WithoutRuntime.sig { params(mark: Mark, within: Float).returns(T::Boolean) }
      def beside?(mark, within:) = mark.y.between?(top - within * space, bottom + within * space)

      # Spaces between a mark and its outer lines.
      T::Sig::WithoutRuntime.sig { params(mark: Mark).returns(Float) }
      def distance(mark) = [0.0, top - mark.y, mark.y - bottom].max / space

      # The number of the bar that is there, or of the nearest one.
      T::Sig::WithoutRuntime.sig { params(x: Float).returns(Integer) }
      def bar_at(x)
        distances = bars.map { |bar| [0.0, bar.box.left - x, x - bar.box.right].max }
        T.must(distances.each_with_index.min_by(&:first)).last
      end
    end
  end
end
