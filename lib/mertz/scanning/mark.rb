# typed: strict
# frozen_string_literal: true

module Mertz
  module Scanning
    # Where something is on a page, in pixels from its upper left corner.
    class Box < T::Struct
      extend T::Sig

      const :left, Float
      const :top, Float
      const :right, Float
      const :bottom, Float

      T::Sig::WithoutRuntime.sig { returns(Float) }
      def width = right - left

      T::Sig::WithoutRuntime.sig { returns(Float) }
      def height = bottom - top

      T::Sig::WithoutRuntime.sig { returns(Float) }
      def x = (left + right) / 2

      T::Sig::WithoutRuntime.sig { returns(Float) }
      def y = (top + bottom) / 2

      # How much of the two together they share, from 0 to 1.
      T::Sig::WithoutRuntime.sig { params(other: Box).returns(Float) }
      def overlap(other)
        across, down = shared_width(other), shared_height(other)
        return 0.0 unless across.positive? && down.positive?

        across * down / (width * height + other.width * other.height - across * down)
      end

      # Negative if there is a gap between them.
      T::Sig::WithoutRuntime.sig { params(other: Box).returns(Float) }
      def shared_width(other) = [right, other.right].min - [left, other.left].max

      T::Sig::WithoutRuntime.sig { params(other: Box).returns(Float) }
      def shared_height(other) = [bottom, other.bottom].min - [top, other.top].max
    end

    # What the first model says about a note or a rest besides its name, with the odds of each answer.
    class Traits < T::Struct
      # Lines and spaces from the middle line of the staff, and how sure that is.
      const :place, T.nilable(Integer)
      const :place_odds, Float
      const :dots, T::Array[Float]
      const :voices, T::Array[Float]
      const :graces, T::Array[Float]
      const :stems, T::Array[Float]
    end

    # A sign on a page.
    class Mark < T::Struct
      extend T::Sig

      # The odds of each name that it might have, by its number in the vocabulary.
      const :names, T::Hash[Integer, Float]

      # How likely it is that there is a sign at all.
      const :odds, Float

      # How many readings were made into this one.
      const :count, Integer, default: 1
      const :traits, T.nilable(Traits)

      # Whether nobody saw it, and it was added because music needs a bar around it.
      const :added, T::Boolean, default: false
      prop :box, Box

      # The staff on the page, and the bar on the staff.
      prop :staff, T.nilable(Integer)
      prop :bar, T.nilable(Integer)

      T::Sig::WithoutRuntime.sig { returns(String) }
      def name = @name ||= T.let(Vocabulary::SIGNS.fetch(T.must(names.max_by(&:last)).first), T.nilable(String))

      T::Sig::WithoutRuntime.sig { returns(String) }
      def family = @family ||= T.let(Vocabulary.family(name), T.nilable(String))

      T::Sig::WithoutRuntime.sig { returns(Float) }
      def x = box.x

      T::Sig::WithoutRuntime.sig { returns(Float) }
      def y = box.y

      # A bar that was seen.
      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def bar? = family == "measure"

      # Something that takes time.
      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def timed? = %w[note rest].include?(family)
    end
  end
end
