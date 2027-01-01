# typed: strict
# frozen_string_literal: true

module Mertz
  module Scanning
    # What the second model gets to see of each sign: what it may be, and where it is in its bar and its system. The
    # names and the scales are the model's own.
    class Tokens
      extend T::Sig

      # The likeliest names of a sign.
      NAMES = 3

      # More staves in a system than this count as this many, and so do more readings and more signs in a bar.
      STAVES = 16
      COUNT = 4
      CROWD = 64

      # The model knows no place by this number, and doesn't doubt an added bar more than this.
      NOWHERE = -99
      ADDED_ODDS = 0.5
      NOTHING = T.let(
        {place: NOWHERE, place_odds: 0.0, dots: [0.0] * 4, voices: [0.0] * 4, graces: [0.0] * 3, stems: [0.0] * 3}.freeze,
        T::Hash[Symbol, T.untyped]
      )

      # What the model was trained with and never needs.
      UNUSED = T.let({cls_mask: 0, attr_mask: 0, pad: false}.freeze, T::Hash[Symbol, T.untyped])

      T::Sig::WithoutRuntime.sig { params(layout: Layout).void }
      def initialize(layout)
        @layout = layout
        @staves = T.let(layout.staves, T::Array[Staff])
        @first_bars = T.let(first_bars, T::Array[Integer])
      end

      # In the order that music is read: by system, staff and bar, each bar before what is in it.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Mark]) }
      def marks
        @marks ||= T.let(
          @layout.marks.sort_by { |mark| [T.must(mark.staff), T.must(mark.bar), mark.bar? ? 0 : 1, mark.x, mark.y] },
          T.nilable(T::Array[Mark])
        )
      end

      # All that the model wants to know about these marks. Systems and bars are counted from the first that it sees.
      T::Sig::WithoutRuntime.sig { params(marks: T::Array[Mark]).returns(T::Hash[Symbol, T.untyped]) }
      def of(marks)
        rows = marks.map { |mark| row(mark) }
        columns = T.must(rows.first).keys.to_h { |name| [name, rows.map { |row| row.fetch(name) }] }
        %i[sys col].each do |name|
          numbers = columns.fetch(name)
          columns[name] = numbers.map { |number| number - numbers.min }
        end

        columns.transform_values { |values| [values] }
      end

      private

      # How many bars there are before each system.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
      def first_bars
        @layout.systems.each_with_object([0]) { |staves, sums| sums << sums.last + Layout.bar_count(staves) }
      end

      T::Sig::WithoutRuntime.sig { params(mark: Mark).returns(T::Hash[Symbol, T.untyped]) }
      def row(mark)
        staff = T.must(@staves[T.must(mark.staff)])
        {
          fam: Vocabulary::FAMILY_INDEX.fetch(mark.family),
          p: mark.added ? ADDED_ODDS : mark.odds,
          geo: places(mark, staff:),
          staffpos: [staff.place, STAVES - 1].min,
          nstaves: [T.must(@layout.systems[staff.system]).size, STAVES].min,
          sys: staff.system,
          col: T.must(@first_bars[staff.system]) + T.must(mark.bar),
          **names(mark),
          **traits(mark),
          **UNUSED
        }
      end

      T::Sig::WithoutRuntime.sig { params(mark: Mark).returns(T::Hash[Symbol, T.untyped]) }
      def names(mark)
        names = mark.names.sort_by { |_, odds| -odds }.first(NAMES)
        names << [0, 0.0] while names.size < NAMES
        {cls_ids: names.map(&:first), cls_p: names.map(&:last)}
      end

      T::Sig::WithoutRuntime.sig { params(mark: Mark).returns(T::Hash[Symbol, T.untyped]) }
      def traits(mark)
        known = mark.traits if mark.timed?
        values = known ? known.serialize.transform_keys(&:to_sym) : NOTHING
        {
          pos_v: values[:place] || NOWHERE,
          pos_p: values[:place] ? values[:place_odds] : 0.0,
          dots_p: values[:dots],
          voice_p: values[:voices],
          grace_p: values[:graces],
          stem_p: values[:stems]
        }
      end

      T::Sig::WithoutRuntime.sig { params(mark: Mark, staff: Staff).returns(T::Array[Float]) }
      def places(mark, staff:)
        bar = T.must(staff.bars[T.must(mark.bar)])
        [*in_bar(mark, bar:, staff:), *in_system(mark, staff:), *counted(mark, staff:)]
      end

      T::Sig::WithoutRuntime.sig { params(mark: Mark, bar: Mark, staff: Staff).returns(T::Array[Float]) }
      def in_bar(mark, bar:, staff:)
        space = bar.added ? staff.space : [1.0, bar.box.height / Staves::HEIGHT].max
        middle = bar.added ? staff.middle : bar.y
        from_left = mark.x - bar.box.left
        [
          from_left / space / 10,
          from_left / [1.0, bar.box.width].max,
          (middle - mark.y) / (space / 2) / 10,
          mark.box.width / space / 10,
          mark.box.height / space / 10,
          bar.box.width / space / 50
        ]
      end

      T::Sig::WithoutRuntime.sig { params(mark: Mark, staff: Staff).returns(T::Array[Float]) }
      def in_system(mark, staff:)
        staves = T.must(@layout.systems[staff.system])
        left, right = staves.map(&:left).min.to_f, staves.map(&:right).max.to_f
        top, bottom = staves.map(&:top).min.to_f, staves.map(&:bottom).max.to_f
        [(mark.x - left) / [1.0, right - left].max, (mark.y - top) / [1.0, bottom - top].max]
      end

      T::Sig::WithoutRuntime.sig { params(mark: Mark, staff: Staff).returns(T::Array[Float]) }
      def counted(mark, staff:)
        crowd = @layout.contents.fetch([T.must(mark.staff), T.must(mark.bar)]).size
        yes = [mark.bar == 0, mark.bar == staff.bars.size - 1, mark.added].map { |one| one ? 1.0 : 0.0 }
        [*yes, [mark.count, COUNT].min.fdiv(COUNT), [crowd, CROWD].min.fdiv(CROWD)]
      end
    end
  end
end
