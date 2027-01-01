# typed: strict
# frozen_string_literal: true

module Mertz
  module Tabs
    # The hairpins on a page: what each line of music has of them, and where there is room.
    class Hairpins
      extend T::Sig

      # In points. The open end, half of the way up, and the shortest that there is.
      OPEN = 2.2
      SHORTEST = 8.0

      # From a word to a hairpin.
      GAP = 4.0

      LINE = 0.6

      # A stretch of a line, from left to right.
      Stretch = T.type_alias { [Float, Float] }

      # One of them, or its part on one line. The openings are at its left and its right end, from 0 to 1.
      class Part < T::Struct
        const :stretch, Stretch
        const :openings, [Float, Float]
      end

      T::Sig::WithoutRuntime.sig { params(tab: Tab).void }
      def initialize(tab)
        finish = T.must(tab.measures.last).stop
        @swells = T.let(
          Songs::Loudness.paired(tab.markings.hairpins, finish:),
          T::Array[Songs::Loudness::Swell]
        )
      end

      # What a line of music has of each. It is given as its measures and where each of them starts. words are what is in
      # the same row, from the left, and the block says how wide each is. A hairpin that has no room is left out.
      T::Sig::WithoutRuntime.sig do
        params(
          placed: T::Array[[Page::Box, Float]],
          words: T::Array[Page::Word],
          scale: Float,
          width: T.proc.params(word: Page::Word).returns(Float)
        )
          .returns(T::Array[Part])
      end
      def parts(placed, words:, scale:, &width)
        from, to = ends_of(placed)
        taken = words.map { |word| [word.x, word.x + width.call(word)] }
        on(placed).filter_map do |swell|
          start, stop = [swell.start, from].max, [swell.stop, to].min
          left, right = [start, stop].map { |tick| x_at(tick, placed:, scale:) }
          left, right = free(T.must(left), T.must(right), taken:)
          next if right - left < SHORTEST

          Part.new(stretch: [left, right], openings: [opening(swell, tick: start), opening(swell, tick: stop)])
        end
      end

      # y is its middle.
      T::Sig::WithoutRuntime.sig { params(part: Part, pen: Pen, y: Float).void }
      def self.draw(part, pen:, y:)
        left, right = part.stretch
        from, to = part.openings
        [OPEN, -OPEN].each do |edge|
          pen.line(from: [left, y + edge * from], to: [right, y + edge * to], width: LINE)
        end
      end

      private

      # Those that go on in a line.
      T::Sig::WithoutRuntime.sig {
        params(placed: T::Array[[Page::Box, Float]]).returns(T::Array[Songs::Loudness::Swell])
      }
      def on(placed)
        from, to = ends_of(placed)
        @swells.select { |swell| swell.start < to && swell.stop > from }
      end

      # Its first tick, and the one after its last.
      T::Sig::WithoutRuntime.sig { params(placed: T::Array[[Page::Box, Float]]).returns([Integer, Integer]) }
      def ends_of(placed) = [T.must(placed.first).first.measure.start, T.must(placed.last).first.measure.stop]

      T::Sig::WithoutRuntime.sig {
        params(tick: Integer, placed: T::Array[[Page::Box, Float]], scale: Float).returns(Float)
      }
      def x_at(tick, placed:, scale:)
        box, left = placed.find { |one, _| one.measure.include?(tick) } || T.must(placed.last)
        left + box.x_at(tick) * scale
      end

      T::Sig::WithoutRuntime.sig { params(swell: Songs::Loudness::Swell, tick: Integer).returns(Float) }
      def opening(swell, tick:)
        share = (tick - swell.start).fdiv(swell.stop - swell.start)
        swell.way.positive? ? share : 1 - share
      end

      # What the words leave of a stretch.
      T::Sig::WithoutRuntime.sig { params(left: Float, right: Float, taken: T::Array[Stretch]).returns(Stretch) }
      def free(left, right, taken:)
        taken.each do |start, stop|
          next if stop + GAP < left || start > right

          start <= left + GAP ? left = stop + GAP : right = [right, start - GAP].min
        end

        [left, right]
      end
    end
  end
end
