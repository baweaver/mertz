# typed: strict
# frozen_string_literal: true

module Mertz
  module Scanning
    # Reads printed music from a picture or a PDF, page after page, and makes one score of it.
    class Scanner
      extend T::Sig

      # What is on one page.
      class Sheet < T::Struct
        const :marks, T::Array[Mark]
        const :layout, Layout
        const :readings, T::Hash[Mark, Reading]
      end

      T::Sig::WithoutRuntime.sig { params(files: Files).void }
      def initialize(files: Files.new)
        @finder = T.let(Finder.new(files:), Finder)
        @weigher = T.let(Weigher.new(files:), Weigher)
      end

      # The MusicXML of a file. pages are those to take of a PDF, or nil for all.
      T::Sig::WithoutRuntime.sig { params(name: String, pages: T.nilable(T::Range[Integer])).returns(String) }
      def call(name, pages: nil)
        sheets = Page.open(name, numbers: pages) { |found| found.map { |page| sheet(page) } }
        sheets.reject! { |sheet| sheet.layout.staves.empty? }
        raise Error, "There is no music on #{name}, or none that Mertz can read" if sheets.empty?

        lines = Assembly.new(sheets).false_lines
        sheets = sheets.each_with_index.map { |sheet, index| corrected(sheet, without: T.must(lines[index])) }
        Engraving.new(Assembly.new(sheets).call, players: players(sheets)).to_s
      end

      private

      T::Sig::WithoutRuntime.sig { params(page: Page).returns(Sheet) }
      def sheet(page) = arranged(@finder.call(page))

      # The marks in their bars, with what they mean there. without are the places of lines that aren't barlines.
      T::Sig::WithoutRuntime.sig {
        params(marks: T::Array[Mark], without: T::Hash[Integer, T::Array[Float]]).returns(Sheet)
      }
      def arranged(marks, without: {})
        layout = Layout.new(marks, without:)
        Sheet.new(marks:, layout:, readings: layout.staves.empty? ? {} : @weigher.call(layout))
      end

      T::Sig::WithoutRuntime.sig { params(sheet: Sheet, without: T::Hash[Integer, T::Array[Float]]).returns(Sheet) }
      def corrected(sheet, without:) = without.empty? ? sheet : arranged(sheet.marks, without:)

      # Which staves of a system each player reads, from the largest one.
      T::Sig::WithoutRuntime.sig { params(sheets: T::Array[Sheet]).returns(T::Array[T::Array[Integer]]) }
      def players(sheets)
        largest = T.must(sheets.flat_map { |sheet| sheet.layout.systems }.max_by(&:size))
        largest.slice_when { |staff, _| !staff.braced }.map { |staves| staves.map(&:place) }
      end
    end
  end
end
