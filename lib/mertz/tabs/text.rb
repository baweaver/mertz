# typed: strict
# frozen_string_literal: true

module Mertz
  module Tabs
    # Writes a tab as plain text: a few facts, then a column for each onset.
    class Text
      extend T::Sig

      # How many onsets go on a line.
      COLUMNS = 28

      # How many of the hardest measures to name.
      HARDEST = 6

      # How many of the notes left out to list by name.
      LISTED = 40

      # Room for the name of a string.
      LABEL_WIDTH = 2

      # A chord to print. frets are by string, hand is where the hand is by then.
      class Column < T::Struct
        const :measure, Integer
        const :frets, T::Hash[Integer, String]
        const :hand, T.nilable(Integer)
      end

      # Six strings of tab as they grow to the right, with measure numbers above and hand
      # positions below.
      class Lines
        extend T::Sig

        sig { params(names: T::Array[String]).void }
        def initialize(names)
          @rows = T.let(names.map { |name| "#{name.ljust(LABEL_WIDTH)}|" }, T::Array[String])
          @numbers = T.let(" " * (LABEL_WIDTH + 1), String)
          @positions = T.let("p".ljust(LABEL_WIDTH + 1), String)
          @measure = T.let(nil, T.nilable(Integer))
          @hand = T.let(nil, T.nilable(Integer))
        end

        sig { params(column: Column).void }
        def add(column)
          start_measure(column.measure) if column.measure != @measure
          show_hand(column.hand) if column.hand && column.hand != @hand
          size = T.must(column.frets.values.map(&:size).max) + 1
          @rows = @rows.each_with_index.map { |row, string|
            row + column.frets.fetch(string, "").ljust(size, "-")
          }
        end

        sig { returns(String) }
        def to_s = [@numbers, *@rows.reverse.map { |row| "#{row}|" }, @positions].join("\n")

        private

        sig { params(number: Integer).void }
        def start_measure(number)
          if @measure
            @rows = @rows.map { |row| "#{row}|" }
            # Keeps neighboring numbers apart.
            @numbers += " "
            @positions += " "
          end

          @numbers = @numbers.ljust(width) + number.to_s
          @measure = number
        end

        sig { params(hand: T.nilable(Integer)).void }
        def show_hand(hand)
          @positions = @positions.ljust(width) + hand.to_s
          @hand = hand
        end

        sig { returns(Integer) }
        def width = T.must(@rows.first).size
      end

      sig { params(tab: Tab).void }
      def initialize(tab)
        @tab = tab
      end

      sig { returns(String) }
      def to_s
        blocks = columns.each_slice(COLUMNS).map { |some| block(some) }
        "#{header.join("\n")}\n#{blocks.join("\n\n")}\n"
      end

      private

      sig { returns(T::Array[String]) }
      def header
        result, grade = @tab.result, @tab.grade
        names = @tab.string_names.join(" ")
        speed, barres = grade.speed.round(1), format("%.0f", grade.barres * 100)
        [
          @tab.title,
          "Tuning: #{names}   Capo: #{result.capo}   " \
            "Transposed: #{format("%+d", result.transpose)}",
          "Difficulty: #{@tab.difficulty}   (#{speed} onsets/s, barre on #{barres}% of them)",
          "Hardest bars: #{hardest_measures.join(", ")}",
          *tempos,
          *changes,
          "Columns are note onsets, not evenly spaced time. p = hand position.\n"
        ]
      end

      # Where the tempo changes, such as "14 Agitato 132".
      sig { returns(T::Array[String]) }
      def tempos
        marks = @tab.tempo_marks.to_h { |tick, bpm| [tick.round, bpm.round.to_s] }
        words = @tab.markings.cues.select(&:words).group_by(&:tick)
        places = [*marks.keys, *words.keys].uniq.sort.map { |tick|
          said = words.fetch(tick, []).map(&:words)
          [@tab.measure_at(tick).number, *said, marks[tick]].compact.join(" ")
        }
        marks.empty? ? [] : ["Tempo by bar: #{places.join(", ")}"]
      end

      # What differs from the MIDI.
      sig { returns(T::Array[String]) }
      def changes
        result, kept = @tab.result, @tab.kept
        lines = [kept ? "Kept from the original: #{kept}" : fitted]
        lines << "Left out to make it easier: #{@tab.shed} notes" if @tab.shed.positive?
        lines << "Left out (bar:note): #{names_left_out}" if result.dropped.any?
        bars = numbers(result.octaved.keys).join(", ")
        lines << "Octaved to stay in position, bars: #{bars}" if result.octaved.any?
        lines << "Notes corrected from the MIDI: #{@tab.corrected}" if @tab.corrected.positive?
        lines
      end

      # What it took to play the music as it is written.
      sig { returns(String) }
      def fitted
        result = @tab.result
        "Changed from the MIDI: #{result.dropped.size} notes left out as unplayable, " \
          "#{result.moved} moved an octave to fit the guitar, " \
          "#{result.octaved.values.sum} to stay in position"
      end

      # The measures with the most expensive single moment.
      sig { returns(T::Array[Integer]) }
      def hardest_measures
        costs = @tab
          .steps
          .group_by { |step|
            @tab.measure_at(step.tick).number
          }
          .transform_values { |steps|
            T.must(steps.map(&:cost).max)
          }
        Common::Sorting.stable_sort_by(costs.keys) { |number| -costs.fetch(number) }.first(HARDEST).sort
      end

      sig { returns(String) }
      def names_left_out
        dropped = @tab.result.dropped
        names = dropped.first(LISTED).map { |tick, pitch|
          "#{@tab.measure_at(tick).number}:#{Theory::Semitones.note_name(pitch)}"
        }
        "#{names.join(", ")}#{" ..." if dropped.size > LISTED}"
      end

      sig { params(ticks: T::Array[Integer]).returns(T::Array[Integer]) }
      def numbers(ticks) = ticks.map { |tick| @tab.measure_at(tick).number }.uniq.sort

      sig { returns(T::Array[Column]) }
      def columns
        hand = T.let(nil, T.nilable(Integer))
        @tab.steps.map do |step|
          hand, = Guitar::Hand.fitted.move(hand, shape: step.shape)
          Column.new(
            measure: @tab.measure_at(step.tick).number,
            frets: step.shape.places.to_h { |place| [place[1], @tab.fret_label(place, tick: step.tick)] },
            hand:
          )
        end
      end

      # Six lines of tab, with measure numbers above and hand positions below.
      sig { params(columns: T::Array[Column]).returns(String) }
      def block(columns)
        lines = Lines.new(@tab.string_names)
        columns.each { |column| lines.add(column) }
        lines.to_s
      end
    end
  end
end
