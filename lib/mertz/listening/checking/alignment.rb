# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Checking
      # The way through a recording that follows the harmony of a tab, which may run at another
      # speed and be in another key.
      class Alignment
        extend T::Sig

        # Seconds in a slice, and the most a chord counts after it was struck.
        SLICE = 0.4
        RINGING = 1.5

        # What a slice costs even if it fits, and staying in one of the two while the other goes on.
        PRICE = 1.02
        WAITING = 1.3

        Names = T.type_alias { T::Array[T::Array[Float]] }

        sig { params(moments: Judging::Oddities::Moments, ear: Sections::Ear).void }
        def initialize(moments, ear:)
          @rows = T.let((SLICE / Sections::Ear::STEP).round, Integer)
          theirs = (0...ear.size).step(@rows).map { |row| ear.names(row...row + @rows) }
          mine = names_in(moments)
          @path = T.let(path(mine, theirs: turned(theirs, to: mine)), T::Array[Integer])
        end

        # Seconds in the recording for seconds in the tab.
        sig { params(seconds: Float).returns(Float) }
        def time_of(seconds)
          slice = (seconds / SLICE).floor
          part = seconds / SLICE - slice
          (T.must(@path[slice.clamp(0, @path.size - 1)]) + part) * @rows * Sections::Ear::STEP
        end

        private

        sig { params(moments: Judging::Oddities::Moments).returns(Names) }
        def names_in(moments)
          last = T.must(moments.last).seconds
          slices = Array.new((last / SLICE).ceil + 1) { Array.new(OCTAVE, 0.0) }
          moments.zip(moments.drop(1)).each do |moment, following|
            stop = [moment.seconds + RINGING, last].min
            stop = [stop, following.seconds].max if following
            (moment.seconds / SLICE).floor.upto((stop / SLICE).floor) { |at|
              moment.notes.each { |note|
                slices[at]&.then { |slice| slice[note.pitch % OCTAVE] += 1 }
              }
            }
          end

          slices.map { |slice| unit(slice) }
        end

        sig { params(names: T::Array[Float]).returns(T::Array[Float]) }
        def unit(names)
          length = Math.sqrt(names.sum { |name| name * name })
          length.zero? ? names : names.map { |name| name / length }
        end

        sig { params(one: T::Array[Float], other: T::Array[Float]).returns(Float) }
        def alike(one, other) = one.zip(other).sum(0.0) { |a, b| a * T.must(b) }

        # In the key of the tab.
        sig { params(theirs: Names, to: Names).returns(Names) }
        def turned(theirs, to:)
          mine, others = [to, theirs].map { |slices| slices.transpose.map { |name| name.sum(0.0) } }
          key = T.must((0...OCTAVE).max_by { |by| alike(T.must(mine), T.must(others).rotate(by)) })
          theirs.map { |slice| slice.rotate(key) }
        end

        # The cheapest way through both, as a slice of the recording for each of the tab's.
        sig { params(mine: Names, theirs: Names).returns(T::Array[Integer]) }
        def path(mine, theirs:)
          table = T.let([], T::Array[T::Array[[Float, Integer, Integer]]])
          mine.each_with_index do |slice, row|
            line = T.let([], T::Array[[Float, Integer, Integer]])
            table << line
            theirs.each_with_index do |other, column|
              line << best(table, row:, column:, cost: PRICE - alike(slice, other))
            end
          end

          followed(table)
        end

        # What it costs to get to a place, and where from.
        sig do
          params(table: T::Array[T::Array[[Float, Integer, Integer]]], row: Integer, column: Integer, cost: Float)
            .returns([Float, Integer, Integer])
        end
        def best(table, row:, column:, cost:)
          ways = [[1, 0, WAITING], [0, 1, WAITING], [1, 1, 1]].filter_map { |down, along, times|
            from, at = row - down.to_i, column - along.to_i
            [T.must(T.must(table[from])[at]).first + cost * times, from, at] if from >= 0 && at >= 0
          }
          ways.min || [cost, -1, -1]
        end

        sig { params(table: T::Array[T::Array[[Float, Integer, Integer]]]).returns(T::Array[Integer]) }
        def followed(table)
          row, column = table.size - 1, T.must(table.last).size - 1
          found = Array.new(table.size, 0)
          while row >= 0
            found[row] = column
            _, row, column = T.must(T.must(table[row])[column])
          end

          found
        end
      end
    end
  end
end
