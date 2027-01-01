# typed: strict
# frozen_string_literal: true

module Mertz
  module Scanning
    # Decides where the barlines of a system are, for all of its staves at once. There is one where the first model saw a
    # line, or where one bar ends and the next begins.
    class Bars
      extend T::Sig

      # A line at one place, seen on one staff.
      class Clue < T::Struct
        const :x, Float
        const :staff, Integer
        const :odds, Float

        # Whether it is the edge of a bar, and not a line.
        const :edge, T::Boolean
      end

      # How likely lines and bars have to be to count at all.
      LINE = 0.3
      EDGE = 0.6

      # A line that is sure by itself, and one that needs the edge of a bar beside it.
      SURE = 0.85
      LIKELY = 0.5

      # Edges that make a line without one being seen: the end of a bar and the beginning of the next.
      EDGES = 2

      # The staves of a system that have to show it.
      MOST = 0.75
      HALF = 0.5

      # In spaces: how far lines may be from each other to be the same one, and how far they stay from both ends.
      SAME = 1.0
      LEFT = 2.0
      RIGHT = 1.5

      # The narrowest bar, and the narrowest that may be empty. A repeat sign is that narrow.
      NARROWEST = 2.0
      NARROWEST_EMPTY = 4.0

      # A line that the music says isn't one is this many spaces from where it was found.
      DROPPED = 1.0

      # How close a bar has to be to where it should be to stay.
      KEPT = 1.5

      # Music that a bar needs to have, and how far above and below the system it may be.
      MUSIC = T.let(%w[note rest mRest multiRest mRpt multiRpt].freeze, T::Array[String])
      MUSIC_ODDS = 0.4
      MUSIC_REACH = 4

      # Notes before the first bar or after the last are in a bar that was missed. It goes this much farther than they do.
      BEYOND = 1.5

      # without are the places of lines that aren't any, such as the wavy one before a rolled chord.
      T::Sig::WithoutRuntime.sig {
        params(marks: T::Array[Mark], staves: T::Array[Staff], without: T::Array[Float]).void
      }
      def initialize(marks, staves:, without: [])
        @marks = marks
        @without = without
        @staves = staves
        @space = T.let(staves.sum(0.0, &:space) / staves.size, Float)
        @music = T.let(marks.select { |mark| music?(mark) }, T::Array[Mark])
      end

      # Gives every staff of the system the same bars.
      T::Sig::WithoutRuntime.sig { void }
      def call
        ends = joined(trimmed(widened(edges)))
        @staves.each do |staff|
          staff.bars = ends.each_cons(2).map { |left, right| bar(staff, left: T.must(left), right: T.must(right)) }
          staff.left, staff.right = T.must(ends.first), T.must(ends.last)
        end
      end

      private

      T::Sig::WithoutRuntime.sig { params(mark: Mark).returns(T::Boolean) }
      def music?(mark)
        MUSIC.include?(mark.family) &&
          mark.odds >= MUSIC_ODDS &&
          mark
            .y
            .between?(
              T.must(@staves.first).top - MUSIC_REACH * @space,
              T.must(@staves.last).bottom + MUSIC_REACH * @space
            )
      end

      # Both ends of the system and every barline between them.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Float]) }
      def edges
        left, right = outer
        inside = clues.select { |clue| clue.x > left + LEFT * @space && clue.x < right - RIGHT * @space }.sort_by(&:x)
        groups = inside.slice_when { |one, other| other.x - one.x > SAME * @space }
        places = groups.select { |group| line?(group) }.map { |group| place(group) }
        [left, *places.reject { |x| dropped?(x) }, right]
      end

      T::Sig::WithoutRuntime.sig { params(x: Float).returns(T::Boolean) }
      def dropped?(x) = @without.any? { |line| (line - x).abs <= DROPPED * @space }

      T::Sig::WithoutRuntime.sig { returns([Float, Float]) }
      def outer
        left, right = @staves.map(&:left).min.to_f, @staves.map(&:right).max.to_f
        first, last = @music.map(&:x).minmax
        [
          first && first < left ? first - BEYOND * @space : left,
          last && last > right ? last + BEYOND * @space : right
        ]
      end

      T::Sig::WithoutRuntime.sig { returns(T::Array[Clue]) }
      def clues
        @staves.each_with_index.flat_map do |staff, index|
          bars = staff.bars.select { |bar| bar.odds >= EDGE }
          lines = @marks.select { |mark|
            mark.family == "barLine" && mark.odds >= LINE && staff.beside?(mark, within: 1.0)
          }
          bars.flat_map { |bar|
            [bar.box.left, bar.box.right].map { |x| Clue.new(x:, staff: index, odds: bar.odds, edge: true) }
          } +
            lines.map { |line| Clue.new(x: line.x, staff: index, odds: line.odds, edge: false) }
        end
      end

      # Stems of notes that are struck together are above each other too, so several staves have to agree.
      T::Sig::WithoutRuntime.sig { params(group: T::Array[Clue]).returns(T::Boolean) }
      def line?(group)
        edges, lines = group.partition(&:edge)
        return agreed?(group, lines:) if @staves.size > 1

        surest = lines.map(&:odds).max || 0.0
        surest >= SURE || edges.size >= EDGES || surest >= LIKELY && edges.any?
      end

      T::Sig::WithoutRuntime.sig { params(group: T::Array[Clue], lines: T::Array[Clue]).returns(T::Boolean) }
      def agreed?(group, lines:)
        seen, touched = lines.map(&:staff).uniq.size, group.map(&:staff).uniq.size
        seen >= HALF * @staves.size && touched >= MOST * @staves.size
      end

      T::Sig::WithoutRuntime.sig { params(group: T::Array[Clue]).returns(Float) }
      def place(group)
        lines = group.reject(&:edge)
        columns = (lines.empty? ? group : lines).map(&:x).sort
        T.must(columns[columns.size / 2])
      end

      # A sliver goes to the bar beside it.
      T::Sig::WithoutRuntime.sig { params(ends: T::Array[Float]).returns(T::Array[Float]) }
      def widened(ends)
        while ends.size > 2
          width, index = ends.each_cons(2).map { |left, right| T.must(right) - T.must(left) }.each_with_index.min
          break if T.must(width) >= NARROWEST * @space

          ends.delete_at(T.must(index).zero? ? 1 : T.must(index))
        end

        ends
      end

      # Without an empty bar at either end, such as a new key after the last barline.
      T::Sig::WithoutRuntime.sig { params(ends: T::Array[Float]).returns(T::Array[Float]) }
      def trimmed(ends)
        ends.delete_at(-2) while ends.size > 2 && empty?(T.must(ends[-2]), T.must(ends[-1]))
        ends.delete_at(1) while ends.size > 2 && empty?(T.must(ends[0]), T.must(ends[1]))
        ends
      end

      # Two lines with only a little nothing between them are one.
      T::Sig::WithoutRuntime.sig { params(ends: T::Array[Float]).returns(T::Array[Float]) }
      def joined(ends)
        ends.each_with_index.with_object(T.let([], T::Array[Float])) do |(right, index), kept|
          left = kept.last
          double = left &&
            index.between?(2, ends.size - 2) &&
            right -
            left < NARROWEST_EMPTY *
            @space &&
            empty?(left, right)
          double ? kept[-1] = (left + right) / 2 : kept << right
        end
      end

      T::Sig::WithoutRuntime.sig { params(left: Float, right: Float).returns(T::Boolean) }
      def empty?(left, right) = @music.none? { |mark| mark.x.between?(left, right) }

      T::Sig::WithoutRuntime.sig { params(staff: Staff, left: Float, right: Float).returns(Mark) }
      def bar(staff, left:, right:)
        near = staff.bars.select { |bar|
          (bar.box.left - left).abs < KEPT * @space && (bar.box.right - right).abs < KEPT * @space
        }
        seen = near.max_by(&:odds)
        unless seen
          box = Box.new(left:, right:, top: staff.top, bottom: staff.bottom)
          return Mark.new(names: {Vocabulary::INDEX.fetch("measure") => 1.0}, odds: 0.0, count: 0, added: true, box:)
        end

        seen.tap { |bar| bar.box = Box.new(left:, right:, top: bar.box.top, bottom: bar.box.bottom) }
      end
    end
  end
end
