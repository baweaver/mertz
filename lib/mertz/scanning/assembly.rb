# typed: strict
# frozen_string_literal: true

module Mertz
  module Scanning
    # Puts the bars of all pages in a row, and carries on from each what holds in the next: the key, the clef and the
    # meter. Then it knows when each note starts, and which are tied.
    class Assembly
      extend T::Sig

      T::Sig::WithoutRuntime.sig { params(sheets: T::Array[Scanner::Sheet]).void }
      def initialize(sheets)
        @sheets = sheets
        @most = T.let(sheets.flat_map { |sheet| sheet.layout.systems.map(&:size) }.max || 0, Integer)
        @settings = T.let({}, T::Hash[Integer, Setting])
        @last = T.let({}, T::Hash[Integer, Voices])
        @pages = T.let(pages, T::Array[[Scanner::Sheet, T::Array[Measure]]])
        meter(measures)
        measures.each { |measure| measure.cells.each_value { |cell| cell.voices.place(cell.length) } }
      end

      # A repeat sign that is this likely is one, even if it is the only one and at the very end.
      SURE_REPEAT = 0.9

      T::Sig::WithoutRuntime.sig { returns(T::Array[Measure]) }
      def call
        @pages.each { |sheet, bars| tie(bars, sheet:) }
        measures.tap { |all| finish(all) }
      end

      # For each page, the places of lines that the music says are no barlines, by system.
      T::Sig::WithoutRuntime.sig { returns(T::Array[T::Hash[Integer, T::Array[Float]]]) }
      def false_lines
        @pages.map do |_, bars|
          systems = bars.group_by { |measure| measure.top.staff.system }
          systems.transform_values { |some| FalseLines.new(some).call }.reject { |_, places| places.empty? }
        end
      end

      private

      T::Sig::WithoutRuntime.sig { returns(T::Array[Measure]) }
      def measures = @pages.flat_map(&:last)

      T::Sig::WithoutRuntime.sig { returns(T::Array[[Scanner::Sheet, T::Array[Measure]]]) }
      def pages
        @sheets.each_with_index.map do |sheet, page|
          systems = sheet.layout.systems.each_with_index.map { |staves, index|
            system(staves, sheet:, first: page.zero? && index.zero?)
          }
          [sheet, systems.flatten(1)]
        end
      end

      # A thick line at the end looks like a repeat sign to the first model.
      T::Sig::WithoutRuntime.sig { params(measures: T::Array[Measure]).void }
      def finish(measures)
        last = T.must(measures.last)
        return if measures.count(&:repeat_ends?) > 1 || measures.any?(&:repeat_starts?) || !last.repeat_ends?

        signs = last.top.contents.of("barLine").select { |_, reading| reading.name == Measure::REPEAT_END }
        last.last = signs.none? { |mark, _| mark.odds >= SURE_REPEAT }
      end

      # The bars of a system. One with fewer staves than the others lacks those at the top, such as a singer who hasn't
      # begun yet.
      T::Sig::WithoutRuntime.sig {
        params(staves: T::Array[Staff], sheet: Scanner::Sheet, first: T::Boolean).returns(T::Array[Measure])
      }
      def system(staves, sheet:, first:)
        missing = @most - staves.size
        (0...Layout.bar_count(staves)).map do |index|
          cells = staves.to_h { |staff|
            [staff.place + missing, cell(staff, index:, sheet:, slot: staff.place + missing)]
          }
          Measure.new(cells:, first: first && index.zero?)
        end
      end

      T::Sig::WithoutRuntime.sig {
        params(staff: Staff, index: Integer, sheet: Scanner::Sheet, slot: Integer).returns(Cell)
      }
      def cell(staff, index:, sheet:, slot:)
        bar = T.must(staff.bars[index])
        before = @settings.fetch(slot, Setting.new)
        contents = Contents.new(signs(bar, sheet:), bar:, before:, space: staff.space)
        @settings[slot] = contents.after
        starts, stops = endings(staff, index:, sheet:)
        Cell.new(
          staff:,
          contents:,
          voices: voices(contents, staff:, slot:),
          meter: contents.setting.meter,
          endings: starts,
          ending_stops: stops
        )
      end

      # A bar and everything in it that is real.
      T::Sig::WithoutRuntime.sig { params(bar: Mark, sheet: Scanner::Sheet).returns(T::Array[[Mark, Reading]]) }
      def signs(bar, sheet:)
        marks = sheet.layout.contents.fetch([T.must(bar.staff), T.must(bar.bar)])
        marks.map { |mark| [mark, sheet.readings.fetch(mark)] }.select { |mark, reading|
          mark.equal?(bar) || reading.real?
        }
      end

      # A bar that says to play the last one again has its notes.
      T::Sig::WithoutRuntime.sig { params(contents: Contents, staff: Staff, slot: Integer).returns(Voices) }
      def voices(contents, staff:, slot:)
        last = @last[slot]
        return last if last && contents.repeats_last?

        @last[slot] = Voices.new(contents.events, space: staff.space, shared: staff.shared)
      end

      # The endings that begin in a bar, and whether one stops there. Their brackets are wider than one bar.
      T::Sig::WithoutRuntime.sig {
        params(staff: Staff, index: Integer, sheet: Scanner::Sheet).returns([T::Array[String], T::Boolean])
      }
      def endings(staff, index:, sheet:)
        number = T.must(staff.bars[index]).staff
        brackets = sheet.layout.marks.select { |mark|
          mark.staff == number && mark.family == "ending" && sheet.readings.fetch(mark).real?
        }
        starts = brackets.select { |bracket| staff.bar_at(bracket.box.left + staff.space) == index }
        [
          starts.map { |bracket| sheet.readings.fetch(bracket).kind }.grep(/\A\d\z/),
          brackets.any? { |bracket| staff.bar_at(bracket.box.right - staff.space) == index }
        ]
      end

      # Gives the bars their meter. The first may have to be found out from the notes.
      T::Sig::WithoutRuntime.sig { params(measures: T::Array[Measure]).void }
      def meter(measures)
        opening = measures
          .drop(1)
          .take_while { |measure| !measure.top.contents.any?("meterSig") }
          .unshift(T.must(measures.first))
        found = Meter
          .new(first_odds(measures))
          .call(opening.map { |measure| measure.top.voices }.reject { |voices| voices.lines.empty? })
        opening.each { |measure| measure.cells.each_value { |cell| cell.meter = found } }
        measures.drop(opening.size).each { |measure|
          measure.cells.each_value { |cell| cell.meter = measure.top.meter }
        }
      end

      # What the second model says about the meter of the first bar.
      T::Sig::WithoutRuntime.sig { params(measures: T::Array[Measure]).returns(T::Array[Float]) }
      def first_odds(measures)
        bar = T.must(measures.first).top.contents.bar
        T.must(@sheets.first).readings.fetch(bar).chances.meters
      end

      T::Sig::WithoutRuntime.sig { params(measures: T::Array[Measure], sheet: Scanner::Sheet).void }
      def tie(measures, sheet:)
        arcs = sheet.layout.marks.select { |mark| mark.family == "curve" && sheet.readings.fetch(mark).real? }
        ties = Ties.new(arcs, staves: sheet.layout.staves)
        lines = Hash.new { |all, voice| all[voice] = [] }
        measures.each do |measure|
          measure.cells.each { |slot, cell|
            cell.voices.lines.each { |voice, events| lines[[slot, voice]].concat(events) }
          }
        end

        lines.each_value { |line| ties.apply(line.uniq) }
      end
    end
  end
end
