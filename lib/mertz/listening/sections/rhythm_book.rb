# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Sections
      # The few rhythms that a piece is made of, and every measure in the one that suits it. In half of 98
      # written pieces no more than one measure in six has a rhythm that no other has. In what is heard
      # from a recording it is three in four.
      #
      # A rhythm costs something, and so does everything that a measure has to change to fit one. The
      # rhythms that cost the least together are the book. So a rhythm that is really there gets in, even
      # if it comes once, and one that is off by a sixteenth doesn't.
      class RhythmBook
        extend T::Sig

        Bar = T.type_alias { Repeats::Bar }
        Rhythm = T.type_alias { T::Array[Integer] }

        # What a rhythm costs, where a note that was heard for sure costs 1 to leave out.
        NEW = 2.0

        # What it costs to add a note where nothing was heard, and less if there is a trace.
        ADDED = 0.6

        # More than any measure would pay, for one that has no rhythm yet.
        WITHOUT = 6.0

        # A meter with fewer measures has too little to go by.
        FEWEST = 4

        # A note that is surer than this stays, though it isn't in the rhythm.
        SURE = 0.85

        # In ticks: how far a note may be moved.
        BESIDE = T.let([-12, 12, -6, 6].freeze, T::Array[Integer])

        # Measures to ask for a note that is missing.
        NEAREST = 3

        # heard has everything, and bars what is taken for a note.
        sig { params(bars: T::Array[Bar], heard: T::Array[Bar], lengths: T::Array[Integer]).void }
        def initialize(bars, heard:, lengths:)
          @bars = bars
          @heard = heard
          @lengths = lengths
          @sure = T.let(bars.map { |bar| surest(bar) }, T::Array[T::Hash[Integer, Float]])
          @traces = T.let(heard.map { |bar| surest(bar) }, T::Array[T::Hash[Integer, Float]])
        end

        # Every measure in its rhythm.
        sig { returns(T::Array[Bar]) }
        def call
          @bars.each_with_index.map do |bar, index|
            rhythm = rhythms[index]
            rhythm ? filled(fitted(bar, rhythm:), rhythm:, index:) : bar
          end
        end

        # The rhythm of each measure, as ticks from its barline, or nil where there is none to go by.
        sig { returns(T::Array[T.nilable(Rhythm)]) }
        def rhythms
          @rhythms ||= T.let(
            begin
              found = Array.new(@bars.size)
              @bars.each_index.group_by { |index| @lengths[index] }.each_value do |indexes|
                filled = indexes.reject { |index| T.must(@bars[index]).empty? }
                chosen_for(filled).each { |index, rhythm| found[index] = rhythm } if filled.size >= FEWEST
              end

              found
            end,
            T.nilable(T::Array[T.nilable(Rhythm)])
          )
        end

        private

        # Ticks => how surely something starts there.
        sig { params(bar: Bar).returns(T::Hash[Integer, Float]) }
        def surest(bar)
          bar.each_with_object({}) { |((place, _), mark), sure| sure[place] = [sure[place] || 0.0, mark.sure].max }
        end

        # The rhythm in the book that each measure pays the least for.
        sig { params(indexes: T::Array[Integer]).returns(T::Hash[Integer, Rhythm]) }
        def chosen_for(indexes)
          tried = indexes.map { |index| T.must(@sure[index]).keys.sort }.uniq
          prices = tried.to_h { |rhythm| [rhythm, indexes.map { |index| price(index, rhythm:) }] }
          book = book_of(prices, measures: indexes.size)
          indexes.each_with_index.to_h { |index, at|
            [index, T.must(book.min_by { |rhythm| prices.fetch(rhythm).fetch(at) })]
          }
        end

        # Adds the rhythm that saves the most, for as long as that is more than it costs.
        sig { params(prices: T::Hash[Rhythm, T::Array[Float]], measures: Integer).returns(T::Array[Rhythm]) }
        def book_of(prices, measures:)
          paid = T.let(Array.new(measures, WITHOUT), T::Array[Float])
          book = T.let([], T::Array[Rhythm])
          loop do
            saved, best = (prices.keys - book)
              .map { |rhythm| [saving(prices.fetch(rhythm), paid:), rhythm] }
              .max_by(&:first)
            break book if best.nil? || (saved.to_f <= NEW && book.any?)

            book << best
            paid = paid.zip(prices.fetch(best)).map { |now, new| [now, new.to_f].min }
          end
        end

        sig { params(prices: T::Array[Float], paid: T::Array[Float]).returns(Float) }
        def saving(prices, paid:) = paid.zip(prices).sum(0.0) { |now, new| [now - new.to_f, 0.0].max }

        # What a measure has to change to be in a rhythm.
        sig { params(index: Integer, rhythm: Rhythm).returns(Float) }
        def price(index, rhythm:)
          sure, traces = T.must(@sure[index]), T.must(@traces[index])
          lost = sure.sum(0.0) { |place, much| rhythm.include?(place) ? 0.0 : much }
          lost + rhythm.sum(0.0) { |place| sure.key?(place) ? 0.0 : ADDED * (1 - (traces[place] || 0.0)) }
        end

        # Notes that are off the rhythm go to the place next to them, or else they go.
        sig { params(bar: Bar, rhythm: Rhythm).returns(Bar) }
        def fitted(bar, rhythm:)
          places = bar.keys.map(&:first)
          bar.each_with_object({}) do |((place, pitch), mark), found|
            to = rhythm.include?(place) ? place : beside(place, rhythm:, places:)
            to ||= place if mark.sure >= SURE
            next unless to

            before = found[[to, pitch]]
            found[[to, pitch]] = mark if before.nil? || before.sure < mark.sure
          end
        end

        # A place that is still free comes first.
        sig { params(place: Integer, rhythm: Rhythm, places: T::Array[Integer]).returns(T.nilable(Integer)) }
        def beside(place, rhythm:, places:)
          near = BESIDE.map { |by| place + by } & rhythm
          near.min_by { |one| places.include?(one) ? 1 : 0 }
        end

        # What is missing from the rhythm: what was faintly heard there, or what the nearest measures in the
        # same rhythm have.
        sig { params(bar: Bar, rhythm: Rhythm, index: Integer).returns(Bar) }
        def filled(bar, rhythm:, index:)
          (rhythm - bar.keys.map(&:first)).each_with_object(bar.dup) do |place, found|
            place, mark = traced(place, index:) || borrowed(place, rhythm:, index:) || next
            found[place] = mark
          end
        end

        sig { params(place: Integer, index: Integer).returns(T.nilable([Repeats::Place, Repeats::Mark])) }
        def traced(place, index:)
          there = T.must(@heard[index]).select { |(at, _), _| at == place }
          best = there.max_by { |_, mark| mark.sure }
          [best.first, best.last.with(sure: [best.last.sure, Repeats::HEARD].max)] if best
        end

        sig do
          params(place: Integer, rhythm: Rhythm, index: Integer).returns(T.nilable([Repeats::Place, Repeats::Mark]))
        end
        def borrowed(place, rhythm:, index:)
          same = rhythms.each_index.select { |other| other != index && rhythms[other] == rhythm }
          votes = same.min_by(NEAREST) { |other| (other - index).abs }.flat_map { |other|
            T.must(@bars[other]).keys.filter_map { |at, pitch| pitch if at == place }
          }
          pitch, = votes.tally.max_by { |one, count| [count, -one] }
          [[place, pitch], Repeats::Mark.new(sure: Repeats::HEARD)] if pitch
        end
      end
    end
  end
end
