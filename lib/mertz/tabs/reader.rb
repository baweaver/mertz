# typed: strict
# frozen_string_literal: true

module Mertz
  module Tabs
    # Reads text tab the way people type it: six rows of dashes and fret numbers, with
    # words and blank lines in between. It gives pitches, strings and frets, since text
    # tab says nothing reliable about rhythm.
    class Reader
      extend T::Sig

      ROWS = 6

      # Old tabs are rarely UTF-8, and any byte is valid in this.
      ENCODING = "ISO-8859-1"

      # The name of a string at the start of a row, such as "e|" or "D-".
      STRING_NAME = T.let(/\A\s*([A-G])[#b]?\s*(?=[|:\-])/i, Regexp)

      # Some tabs draw a held note with this.
      SUSTAIN = "="

      # What the first character of a row can be, once its name is gone.
      ROW_START = T.let(/\A[-|:*\d<h(]/, Regexp)

      # A row has at least this many dashes, and is mostly dashes, digits and bars.
      FEWEST_DASHES = 8
      ROW_CHARACTERS = "-0-9|"
      ROW_SHARE = 0.7

      # Frets from 0 to 19. In "23" it reads two frets, which is what people mean by it.
      FRET = T.let(/1\d|\d/, Regexp)

      LOW_D = "D"

      # The notes struck at each moment, in order.
      T::Sig::WithoutRuntime.sig { params(path: String).returns(T::Array[T::Array[Guitar::Place]]) }
      def self.read(path)
        raise Error, "#{path}: no such file" unless File.file?(path)

        found = new(File.read(path, encoding: "#{ENCODING}:UTF-8")).onsets
        raise Error, "#{path}: there is no text tab in it, with six rows of dashes and frets" if found.empty?

        found
      end

      T::Sig::WithoutRuntime.sig { params(text: String).void }
      def initialize(text)
        @lines = T.let(text.lines(chomp: true), T::Array[String])
        @tuning = T.let(Guitar::Fretboard.parse_tuning("standard"), T::Array[Integer])
      end

      T::Sig::WithoutRuntime.sig { returns(T::Array[T::Array[Guitar::Place]]) }
      def onsets
        systems.flat_map do |rows|
          @tuning = tuning_of(rows)
          onsets_in(rows)
        end
      end

      private

      # Each group of six rows, from the highest string to the lowest.
      T::Sig::WithoutRuntime.sig { returns(T::Array[T::Array[String]]) }
      def systems
        @lines
          .chunk_while { |line, following| row?(line) == row?(following) }
          .select { |lines| row?(T.must(lines.first)) }
          .flat_map { |rows| rows.each_slice(ROWS).to_a }
          .select { |rows| rows.size == ROWS }
      end

      T::Sig::WithoutRuntime.sig { params(line: String).returns(T::Boolean) }
      def row?(line)
        row = without_name(line).strip
        row.count("-") >= FEWEST_DASHES &&
          row.match?(ROW_START) &&
          row.count(ROW_CHARACTERS) > ROW_SHARE *
          row.size
      end

      T::Sig::WithoutRuntime.sig { params(line: String).returns(String) }
      def without_name(line) = line.tr(SUSTAIN, "-").sub(STRING_NAME, "")

      # Only the sixth string is ever expected to differ. Later systems often leave the
      # names out, and keep the tuning of the one before.
      T::Sig::WithoutRuntime.sig { params(rows: T::Array[String]).returns(T::Array[Integer]) }
      def tuning_of(rows)
        names = rows.map { |row| row[STRING_NAME, 1]&.upcase }
        return @tuning unless names.all?

        Guitar::Fretboard.parse_tuning(names.last == LOW_D ? "drop-d" : "standard")
      end

      T::Sig::WithoutRuntime.sig { params(rows: T::Array[String]).returns(T::Array[T::Array[Guitar::Place]]) }
      def onsets_in(rows)
        columns = places_by_column(rows).sort
        together = columns.slice_when { |(column, places), (following, others)|
          following - column > 1 || share_a_string?(places, others)
        }
        together.map { |group| group.flat_map(&:last) }
      end

      # Column => the notes that start there.
      T::Sig::WithoutRuntime.sig { params(rows: T::Array[String]).returns(T::Hash[Integer, T::Array[Guitar::Place]]) }
      def places_by_column(rows)
        found = T.let({}, T::Hash[Integer, T::Array[Guitar::Place]])
        rows.map { |row| without_name(row).lstrip }.each_with_index do |row, index|
          string = ROWS - 1 - index
          row.to_enum(:scan, FRET).each do
            match = T.must(Regexp.last_match)
            fret = match[0].to_i
            place = [T.must(@tuning[string]) + fret, string, fret]
            (found[match.begin(0)] ||= []) << place
          end
        end

        found
      end

      # A fret of two digits can start a column before the notes struck with it. Notes
      # on one string can't have been struck together.
      T::Sig::WithoutRuntime.sig {
        params(places: T::Array[Guitar::Place], others: T::Array[Guitar::Place]).returns(T::Boolean)
      }
      def share_a_string?(places, others)
        places.map { |_, string, _| string }.intersect?(others.map { |_, string, _| string })
      end
    end
  end
end
