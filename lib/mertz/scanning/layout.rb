# typed: strict
# frozen_string_literal: true

module Mertz
  module Scanning
    # Where everything on a page is: its systems, their staves and bars, and which of those each sign belongs to.
    class Layout
      extend T::Sig

      # Spaces from a staff at which a sign isn't part of the music any more.
      FARTHEST = 10.0

      # Spaces to the left and right of the staves that a sign may be.
      BESIDE = 4

      # A place on the staff that is less sure, or farther out, says nothing about which staff it is.
      PLACE_ODDS = 0.5
      PLACE_REACH = 20

      # The start of a repeat belongs to the bar on its right.
      OPENING = "barLine_repeat_start"

      T::Sig::WithoutRuntime.sig { returns(T::Array[T::Array[Staff]]) }
      attr_reader :systems

      T::Sig::WithoutRuntime.sig { returns(T::Array[Staff]) }
      attr_reader :staves

      # Every sign that belongs to a staff, with the bars among them.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Mark]) }
      attr_reader :marks

      # without are the places of lines that aren't barlines, by system.
      T::Sig::WithoutRuntime.sig { params(marks: T::Array[Mark], without: T::Hash[Integer, T::Array[Float]]).void }
      def initialize(marks, without: {})
        @staves = T.let(Staves.new(marks).call, T::Array[Staff])
        @systems = T.let(@staves.empty? ? [] : Systems.new(marks, staves: @staves).call, T::Array[T::Array[Staff]])
        @systems.each_with_index { |staves, index| Bars.new(marks, staves:, without: without.fetch(index, [])).call }
        number_bars
        signs = marks.reject(&:bar?)
        signs.each { |mark| assign(mark) }
        @marks = T.let(@staves.flat_map(&:bars) + signs.select(&:staff), T::Array[Mark])
      end

      # The bars of a system, from left to right.
      T::Sig::WithoutRuntime.sig { params(staves: T::Array[Staff]).returns(Integer) }
      def self.bar_count(staves) = staves.first&.bars&.size || 0

      # What is in each bar of each staff.
      T::Sig::WithoutRuntime.sig { returns(T::Hash[[Integer, Integer], T::Array[Mark]]) }
      def contents
        @contents ||= T.let(
          @marks.group_by { |mark| [T.must(mark.staff), T.must(mark.bar)] },
          T.nilable(T::Hash[[Integer, Integer], T::Array[Mark]])
        )
      end

      private

      T::Sig::WithoutRuntime.sig { void }
      def number_bars
        @staves.each_with_index do |staff, number|
          staff.bars.each_with_index { |bar, index| bar.staff, bar.bar = number, index }
        end
      end

      T::Sig::WithoutRuntime.sig { params(mark: Mark).void }
      def assign(mark)
        x = mark.name == OPENING ? mark.box.right : mark.x
        left, right = @staves.map(&:left).min, @staves.map(&:right).max
        near = @staves.each_with_index.select { |staff, _|
          x.between?(T.must(left) - BESIDE * staff.space, T.must(right) + BESIDE * staff.space)
        }
        staff, number = near.min_by { |one, _| distance(mark, staff: one) }
        return if staff.nil? || distance(mark, staff:) > FARTHEST

        mark.staff, mark.bar = number, staff.bar_at(x)
      end

      # A note between two staves belongs to the one on which its place makes sense.
      T::Sig::WithoutRuntime.sig { params(mark: Mark, staff: Staff).returns(Float) }
      def distance(mark, staff:)
        spaces = staff.distance(mark)
        place = place_of(mark) or return spaces

        wrong = ((staff.middle - mark.y) / (staff.space / 2) - place).abs / 2
        spaces.positive? ? [spaces + 1, wrong].min : wrong
      end

      T::Sig::WithoutRuntime.sig { params(mark: Mark).returns(T.nilable(Integer)) }
      def place_of(mark)
        traits = mark.traits
        return if traits.nil? || mark.family != "note" || traits.place_odds < PLACE_ODDS

        place = traits.place
        place if place && place.abs < PLACE_REACH
      end
    end
  end
end
