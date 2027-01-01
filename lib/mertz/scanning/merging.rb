# typed: strict
# frozen_string_literal: true

module Mertz
  module Scanning
    # The first model may read one sign twice, once as a quarter note and once as a half note. Those are made into one
    # mark that says how likely each is.
    class Merging
      extend T::Sig

      # Signs of a family that share this much are one.
      SAME = 0.5

      # One reading can't rule out everything else.
      SUREST = 0.999

      T::Sig::WithoutRuntime.sig { params(marks: T::Array[Mark]).void }
      def initialize(marks)
        @marks = T.let(marks.sort_by { |mark| -mark.odds }, T::Array[Mark])
      end

      T::Sig::WithoutRuntime.sig { returns(T::Array[Mark]) }
      def call
        groups = T.let([], T::Array[T::Array[Mark]])
        @marks.each do |mark|
          group = groups.find { |others| same?(T.must(others.first), mark) }
          group ? group << mark : groups << [mark]
        end

        groups.map { |group| merged(group) }
      end

      private

      T::Sig::WithoutRuntime.sig { params(one: Mark, other: Mark).returns(T::Boolean) }
      def same?(one, other) = one.family == other.family && one.box.overlap(other.box) >= SAME

      T::Sig::WithoutRuntime.sig { params(group: T::Array[Mark]).returns(Mark) }
      def merged(group)
        first = T.must(group.first)
        weights = Hash.new(0.0)
        group.each { |mark| weights[mark.names.keys.first] += mark.odds }
        total = weights.values.sum
        missed = group.reduce(1.0) { |odds, mark| odds * (1 - [mark.odds, SUREST].min) }
        Mark.new(
          names: weights.transform_values { |weight| weight / total },
          odds: 1 - missed,
          count: group.size,
          traits: first.traits,
          box: first.box
        )
      end
    end
  end
end
