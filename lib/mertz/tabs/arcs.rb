# typed: strict
# frozen_string_literal: true

module Mertz
  module Tabs
    # Where the arcs of slurs go in a line of music: each from the note before to the slurred one, over their string. One
    # that goes over the end of a line is in both, first up to the margin and then to its note.
    class Arcs
      extend T::Sig

      # In points: how much of an arc there is before a note that starts a line.
      CUT = 9.0

      class Arc < T::Struct
        const :from, Float
        const :to, Float
        const :string, Integer
      end

      # slurs are those of a tab.
      sig { params(slurs: T::Hash[Strike, [Integer, Guitar::Place]]).void }
      def initialize(slurs)
        @slurs = slurs
      end

      # places are where the onsets of the line are, by their ticks, and right is where it ends.
      sig { params(places: T::Hash[Integer, Float], right: Float).returns(T::Array[Arc]) }
      def on(places, right:)
        @slurs.filter_map do |(tick, _), (start, place)|
          from, to = places[start], places[tick]
          next unless from || to

          Arc.new(from: from || to - CUT, to: to || right, string: place[1])
        end
      end
    end
  end
end
