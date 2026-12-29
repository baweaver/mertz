# typed: strict
# frozen_string_literal: true

module Mertz
  module Tabs
    # The arcs of the slurs in a tab: each from the note before to the slurred one, over their string.
    class Arcs
      extend T::Sig

      # In points: how much of an arc there is before a note that starts a line.
      CUT = 9.0

      class Arc < T::Struct
        const :from, Float
        const :to, Float
        const :string, Integer
      end

      sig { params(tab: Tab).void }
      def initialize(tab)
        @tab = tab
        # When and where each starts => what it is.
        @starts = T.let(
          tab.slurs.to_h { |(tick, pitch), from|
            place = tab.shapes.fetch(tick).places.find { |one| one.first == pitch }
            [from, T.must(tab.slur(T.must(place), tick:))]
          },
          T::Hash[[Integer, Guitar::Place], String]
        )
      end

      # What stops and what starts at a note, in the words of MusicXML, such as ["stop", "hammer-on"].
      sig { params(place: Guitar::Place, tick: Integer).returns(T::Array[[String, String]]) }
      def at(place, tick:)
        into, following = @tab.slur(place, tick:), @starts[[tick, place]]
        found = T.let([], T::Array[[String, String]])
        found << ["stop", into] if into
        found << ["start", following] if following
        found
      end

      # Draws those in a line of music. y is where its lowest string is.
      sig { params(system: Page::System, pen: Pen, y: Float).void }
      def draw(system, pen:, y:)
        places = system.placed.flat_map { |box, left|
          box.onsets.map { |onset| [onset.tick, left + onset.x * system.scale] }
        }
        on(places.to_h, right: system.right).each { |arc|
          pen.slur(arc.from, to: arc.to, y: y + arc.string * Page::STRING_GAP)
        }
      end

      # places are where the onsets of a line are, by their ticks, and right is where it ends. An arc that goes over the
      # end of a line is in both, first up to the margin and then to its note.
      sig { params(places: T::Hash[Integer, Float], right: Float).returns(T::Array[Arc]) }
      def on(places, right:)
        @tab.slurs.filter_map do |(tick, _), (start, place)|
          from, to = places[start], places[tick]
          next unless from || to

          Arc.new(from: from || to - CUT, to: to || right, string: place[1])
        end
      end
    end
  end
end
