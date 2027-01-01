# typed: strict
# frozen_string_literal: true

module Mertz
  module Songs
    # How loud a line is meant to be, worked out from how hard its notes are struck.
    module Dynamics
      extend T::Sig

      # The tick where it starts, and its name, such as [96, "ppp"].
      Change = T.type_alias { [Integer, String] }

      LOUD = T.let(%w[f ff fff].freeze, T::Array[String])

      # Name => velocity. Most programs spread the names over the whole range.
      USUAL = T.let(
        {
          "ppp" => 16,
          "pp" => 33,
          "p" => 49,
          "mp" => 64,
          "mf" => 80,
          "f" => 96,
          "ff" => 112,
          "fff" => 127
        }.freeze,
        T::Hash[String, Integer]
      )

      # LilyPond keeps them closer together.
      LILYPOND = T.let(
        {
          "ppp" => 53,
          "pp" => 62,
          "p" => 70,
          "mp" => 77,
          "mf" => 86,
          "f" => 95,
          "ff" => 101,
          "fff" => 107
        }.freeze,
        T::Hash[String, Integer]
      )

      # What LilyPond writes for a note with no marking.
      UNMARKED = 90

      # In ticks. Anything shorter is an accent, or a step on the way to somewhere.
      SHORTEST = BAR

      # struck is the velocity at each tick, in order. A line that is struck the same way
      # throughout has no dynamics.
      T::Sig::WithoutRuntime.sig do
        params(struck: T::Array[[Integer, Integer]], scale: T::Hash[String, Integer])
          .returns(T::Array[Change])
      end
      def self.changes(struck, scale:)
        return [] if struck.map(&:last).uniq.size < 2

        struck = struck.reject { |_, velocity| velocity == UNMARKED } if scale.equal?(LILYPOND)
        named = struck.map { |tick, velocity| [tick, nearest(velocity, scale:)] }
        without_accents(merged(named))
      end

      # Only the places where the name changes.
      T::Sig::WithoutRuntime.sig { params(named: T::Array[Change]).returns(T::Array[Change]) }
      def self.merged(named)
        named.chunk_while { |one, following| one.last == following.last }.filter_map(&:first)
      end

      # Takes the shortest away until what is left has time to be heard. The last one lasts
      # to the end. An orchestra may have thousands.
      T::Sig::WithoutRuntime.sig { params(changes: T::Array[Change]).returns(T::Array[Change]) }
      def self.without_accents(changes)
        left = changes.dup
        lengths = Common::Neighbors.in(left).map { |one, following| following.first - one.first }
        while (shortest = lengths.min) && shortest < SHORTEST
          place = T.must(lengths.index(shortest))
          take_away(place, left:, lengths:)
          same = place.positive? && left.dig(place - 1, 1) == left.dig(place, 1)
          take_away(place, left:, lengths:) if same
        end

        left
      end

      # The one before it lasts longer then, unless it was the last one.
      T::Sig::WithoutRuntime.sig { params(place: Integer, left: T::Array[Change], lengths: T::Array[Integer]).void }
      def self.take_away(place, left:, lengths:)
        left.delete_at(place)
        return lengths.pop unless place < lengths.size

        length = T.must(lengths.delete_at(place))
        lengths[place - 1] = T.must(lengths[place - 1]) + length if place.positive?
      end

      T::Sig::WithoutRuntime.sig { params(velocity: Integer, scale: T::Hash[String, Integer]).returns(String) }
      def self.nearest(velocity, scale:)
        T.must(scale.min_by { |_, usual| (usual - velocity).abs }).first
      end
    end
  end
end
