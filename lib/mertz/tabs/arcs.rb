# typed: strict
# frozen_string_literal: true

module Mertz
  module Tabs
    # The arcs of the slurs in a tab: each from the note before to the slurred one, over their string.
    class Arcs
      extend T::Sig

      # In points: how much of an arc there is before a note that starts a line, and how far its ends are from the middle of
      # their frets.
      CUT = 11.0
      ASIDE = 1.0

      # The same where something is struck with it on the next string, which the arc has to go around.
      AROUND = 3.6

      # How far its ends are over their string, which is just over the frets, and its middle over them.
      FOOT = 3.8
      RISE = 5.8
      LINE = 1.0

      # The letter on top of it: its size, and from the arc to its middle.
      LETTER_SIZE = 7
      LETTER_ROW = 3.4
      LETTER_HEIGHT = 5.0
      LETTERS = T.let({Tab::HAMMER_ON => "h", Tab::PULL_OFF => "p"}.freeze, T::Hash[String, String])

      # Above the top string so much is free, under what stands there.
      FREE = 4.0

      class Arc < T::Struct
        extend T::Sig

        const :from, Float
        const :to, Float
        const :string, Integer
        const :letter, String

        # From the top string to the top of its letter, or less than nothing.
        T::Sig::WithoutRuntime.sig { returns(Float) }
        def top
          (string - Guitar::STRINGS + 1) * Page::STRING_GAP + FOOT + RISE + LETTER_ROW + LETTER_HEIGHT / 2
        end
      end

      # How much higher things have to be that stand over the strings, if any of them is over an arc.
      T::Sig::WithoutRuntime.sig { params(arcs: T::Array[Arc], over: T::Array[Hairpins::Stretch]).returns(Float) }
      def self.lift(arcs, over:)
        under = arcs.select { |arc| over.any? { |left, right| left < arc.to && right > arc.from } }
        [(under.map(&:top).max || 0.0) - FREE, 0.0].max
      end

      # y is where the lowest string is.
      T::Sig::WithoutRuntime.sig { params(arc: Arc, pen: Pen, y: Float).void }
      def self.draw(arc, pen:, y:)
        foot = y + arc.string * Page::STRING_GAP + FOOT
        pen.arc(arc.from, to: arc.to, y: foot, rise: RISE, width: LINE)
        middle = (arc.from + arc.to) / 2
        pen.label(arc.letter, x: middle, y: foot + RISE + LETTER_ROW, size: LETTER_SIZE, style: :italic)
      end

      T::Sig::WithoutRuntime.sig { params(tab: Tab).void }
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
        # The same => when the slurred note comes.
        @stops = T.let(
          tab.slurs.to_h { |(tick, _), from| [from, tick] },
          T::Hash[[Integer, Guitar::Place], Integer]
        )
      end

      # What stops and what starts at a note, in the words of MusicXML, such as ["stop", "hammer-on"].
      T::Sig::WithoutRuntime.sig { params(place: Guitar::Place, tick: Integer).returns(T::Array[[String, String]]) }
      def at(place, tick:)
        into, following = @tab.slur(place, tick:), @starts[[tick, place]]
        found = T.let([], T::Array[[String, String]])
        found << ["stop", into] if into
        found << ["start", following] if following
        found
      end

      # Those in a line of music, which ends at right. It is given as its measures and where each of them starts. An arc
      # that goes over the end of a line is in both, first up to the margin and then to its note.
      T::Sig::WithoutRuntime.sig {
        params(placed: T::Array[[Page::Box, Float]], scale: Float, right: Float).returns(T::Array[Arc])
      }
      def on(placed, scale:, right:)
        places = placed.flat_map { |box, left| box.onsets.map { |onset| [onset.tick, left + onset.x * scale] } }.to_h
        @starts.filter_map do |(start, place), name|
          stop = @stops.fetch([start, place])
          from, to = places[start], places[stop]
          next unless from || to

          from = from ? from + aside(start, string: place[1]) : to - CUT
          to = to ? to - aside(stop, string: place[1]) : right
          Arc.new(from:, to:, string: place[1], letter: LETTERS.fetch(name))
        end
      end

      private

      T::Sig::WithoutRuntime.sig { params(tick: Integer, string: Integer).returns(Float) }
      def aside(tick, string:)
        @tab.shapes.fetch(tick).strings.include?(string + 1) ? AROUND : ASIDE
      end
    end
  end
end
