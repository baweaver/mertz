# typed: strict
# frozen_string_literal: true

module Mertz
  module Scanning
    # Finds the staves of a page. A staff is a row of bars next to each other.
    class Staves
      extend T::Sig

      # How likely a bar has to be. Where there is no other staff, less will do if there is music in it.
      LIKELY = 0.25
      POSSIBLE = 0.08

      # The narrowest bar, in spaces. A staff is four of them high.
      NARROWEST = 2.0
      HEIGHT = 4

      # Bars are in one row if they share this much of their height, and not this much of their width.
      SAME_ROW = 0.5
      SAME_BAR = 0.5

      # Spaces that the middle of a doubtful staff keeps from the others.
      APART = 5

      # What a doubtful staff needs to have on it, and how likely that has to be.
      HELD = 3
      HELD_ODDS = 0.3
      HELD_FAMILIES = T.let(%w[note rest clef].freeze, T::Array[String])
      REACH = 0.5

      T::Sig::WithoutRuntime.sig { params(marks: T::Array[Mark]).void }
      def initialize(marks)
        @marks = marks
      end

      # From the top of the page to the bottom.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Staff]) }
      def call
        sure, doubtful = bars.partition { |bar| bar.odds >= LIKELY }
        staves = rows(sure)
        apart = doubtful.select { |bar| staves.none? { |staff| (bar.y - staff.middle).abs < APART * staff.space } }
        (staves + rows(apart).select { |staff| music?(staff) }).sort_by(&:middle)
      end

      private

      T::Sig::WithoutRuntime.sig { returns(T::Array[Mark]) }
      def bars
        @marks.select do |mark|
          mark.bar? && mark.odds >= POSSIBLE && mark.box.width >= NARROWEST * mark.box.height / HEIGHT
        end
      end

      T::Sig::WithoutRuntime.sig { params(bars: T::Array[Mark]).returns(T::Array[Staff]) }
      def rows(bars)
        groups = T.let([], T::Array[T::Array[Mark]])
        bars.each do |bar|
          touching, others = groups.partition { |group| group.any? { |other| same_row?(bar.box, other.box) } }
          groups = [*others, [bar, *touching.flatten(1)]]
        end

        groups.map { |group| staff(single(group.sort_by(&:x))) }
      end

      T::Sig::WithoutRuntime.sig { params(one: Box, other: Box).returns(T::Boolean) }
      def same_row?(one, other)
        one.shared_height(other) >= SAME_ROW *
          [one.height, other.height].min &&
          one.shared_width(other) < SAME_BAR *
          [one.width, other.width].min
      end

      # Of two that are mostly the same bar, the likelier one.
      T::Sig::WithoutRuntime.sig { params(row: T::Array[Mark]).returns(T::Array[Mark]) }
      def single(row)
        row.each_with_object(T.let([], T::Array[Mark])) do |bar, kept|
          last = kept.last
          twice = last && last.box.shared_width(bar.box) > SAME_BAR * [last.box.width, bar.box.width].min
          kept.pop if twice && bar.odds > last.odds
          kept << bar unless twice && bar.odds <= last.odds
        end
      end

      T::Sig::WithoutRuntime.sig { params(row: T::Array[Mark]).returns(Staff) }
      def staff(row)
        top, bottom = middle(row.map { |bar| bar.box.top }), middle(row.map { |bar| bar.box.bottom })
        left, right = T.must(row.first).box.left, T.must(row.last).box.right
        Staff.new(space: [1.0, (bottom - top) / HEIGHT].max, top:, bottom:, left:, right:, bars: row)
      end

      T::Sig::WithoutRuntime.sig { params(places: T::Array[Float]).returns(Float) }
      def middle(places) = T.must(places.sort[places.size / 2])

      T::Sig::WithoutRuntime.sig { params(staff: Staff).returns(T::Boolean) }
      def music?(staff)
        held = @marks.count { |mark|
          HELD_FAMILIES.include?(mark.family) &&
            mark.odds >= HELD_ODDS &&
            mark.x.between?(staff.left, staff.right) &&
            staff.beside?(mark, within: REACH)
        }
        held >= HELD
      end
    end
  end
end
