# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Sections
      # How much of a recording's music a tab carries, from 0 to 100. Every part is compared
      # with what the tab gets in the wrong place of the same recording, so luck counts for
      # nothing. It can't tell whether a tab is beautiful.
      class Likeness
        extend T::Sig

        # What each part is worth.
        PARTS = T.let(
          {rhythm: 0.3, moments: 0.3, harmony: 0.25, flow: 0.15}.freeze,
          T::Hash[Symbol, Float]
        )

        # A part that fails altogether still counts as this much.
        LEAST = 0.01

        # Seconds: how near counts as together, and a gap that is heard as a stop.
        NEAR = 0.06
        STOP = 0.5

        # Seconds that are lined up together, how far that may move them, and by how much at once.
        WINDOW = 6.0
        FURTHEST = 0.4
        NUDGE = 0.02
        PER_SECOND = 0.1

        # How far away the wrong place is, in seconds.
        ELSEWHERE = 41.0

        # A start stands out from the frames around it by this much, and counts up to this much.
        STANDS_OUT = 0.25
        STRONGEST = 2.0
        APART = 3

        # Frames after a start in which its harmony is heard, and how loud a note there is.
        HARMONY = 12
        HEARD = 0.3

        Moments = T.type_alias { Arranging::Oddities::Moments }

        # A frame and how strongly something starts there.
        Start = T.type_alias { [Integer, Float] }

        sig { params(tab: Arranging::Tab, reading: Reading).returns(Likeness) }
        def self.of(tab, reading:) = new(Arranging::Oddities.moments(tab), ear: reading.ear)

        sig { params(moments: Moments, ear: Ear).void }
        def initialize(moments, ear:)
          @moments = moments
          @ear = ear
          @starts = T.let(starts, T::Array[Start])
          @path = T.let(Alignment.new(moments, ear:), Alignment)
        end

        sig { returns(Integer) }
        def score
          (100 * PARTS.map { |part, weight| [T.must(parts[part]), LEAST].max ** weight }.reduce(1.0, :*)).round
        end

        # Each part from 0 to 1.
        sig { returns(T::Hash[Symbol, Float]) }
        def parts
          @parts ||= T.let(
            begin
              here, there = rows, rows(away: ELSEWHERE)
              harmony = harmony_in(here)
              {
                rhythm: beyond(on_time(here), on_time(there)),
                moments: beyond(caught(here), caught(there)),
                harmony: beyond(harmony.max || 0.0, harmony.sum(0.0) / harmony.size),
                flow: flow(here)
              }
            end,
            T.nilable(T::Hash[Symbol, Float])
          )
        end

        sig { returns(String) }
        def to_s
          "#{score} (#{parts.map { |name, value| "#{name} #{(100 * value).round}" }.join(", ")})"
        end

        private

        sig { params(value: Float, luck: Float).returns(Float) }
        def beyond(value, luck) = ((value - luck) / (1 - luck)).clamp(0.0, 1.0)

        sig { returns(T::Array[Start]) }
        def starts
          activity = @ear.activity
          (APART...activity.size - APART).filter_map do |row|
            here = T.must(activity[row])
            top = T.must(activity[row - APART..row + APART]).max
            [row, [here, STRONGEST].min] if here > STANDS_OUT && here == top
          end
        end

        # Where every moment falls in the recording: roughly by harmony, and then by ear.
        sig { params(away: Float).returns(T::Array[Integer]) }
        def rows(away: 0.0)
          seconds = @ear.size * Ear::STEP
          @moments
            .slice_when { |one, other| (one.seconds / WINDOW).floor != (other.seconds / WINDOW).floor }
            .flat_map { |group|
              placed = group.map { |moment| (@path.time_of(moment.seconds) + away) % seconds }
              shift = T.must(
                (-FURTHEST..FURTHEST).step(NUDGE).max_by { |by|
                  placed.count { |time| start_near?(time + by) } - PER_SECOND * by.abs
                }
              )
              placed.map { |time| @ear.row_at(time + shift) }
            }
        end

        sig { params(time: Float).returns(T::Boolean) }
        def start_near?(time)
          row, near = time / Ear::STEP, NEAR / Ear::STEP
          following = @starts.bsearch { |start, _| start >= row - near }
          !following.nil? && following.first <= row + near
        end

        # The share of the tab's moments at which something starts.
        sig { params(rows: T::Array[Integer]).returns(Float) }
        def on_time(rows) = rows.count { |row| start_near?(row * Ear::STEP) }.fdiv(rows.size)

        # The share of what starts, by strength, that the tab has.
        sig { params(rows: T::Array[Integer]).returns(Float) }
        def caught(rows)
          sorted, near = rows.sort, NEAR / Ear::STEP
          hit = @starts.sum(0.0) { |row, strength|
            following = sorted.bsearch { |one| one >= row - near }
            following && following <= row + near ? strength : 0.0
          }
          hit / @starts.sum(0.0, &:last)
        end

        # The share of the tab's notes that sound there, for each key it could be in.
        sig { params(rows: T::Array[Integer]).returns(T::Array[Float]) }
        def harmony_in(rows)
          heard = rows.map { |row| names_at(row) }
          count = @moments.sum { |moment| moment.notes.size }
          (0...OCTAVE).map do |by|
            @moments
              .zip(heard)
              .sum { |moment, names|
                moment.notes.count { |note| T.must(names).include?((note.pitch + by) % OCTAVE) }
              }
              .fdiv(count)
          end
        end

        sig { params(row: Integer).returns(T::Set[Integer]) }
        def names_at(row)
          Ear::PITCHES.select { |pitch| @ear.loudest(pitch, rows: row..row + HARMONY) > HEARD }.to_set { |pitch|
            pitch % OCTAVE
          }
        end

        # How much of the time the tab goes on where the recording does.
        sig { params(rows: T::Array[Integer]).returns(Float) }
        def flow(rows)
          sorted, near = rows.sort, NEAR / Ear::STEP
          stopped = sorted.each_cons(2).sum(0.0) { |one, other|
            one, other = T.must(one), T.must(other)
            between = @starts.count { |row, _| row > one + near && row < other - near }
            (other - one) * Ear::STEP > STOP && between >= 2 ? (other - one).to_f : 0.0
          }
          1.0 - stopped / (T.must(sorted.last) - T.must(sorted.first))
        end
      end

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

        sig { params(moments: Arranging::Oddities::Moments, ear: Ear).void }
        def initialize(moments, ear:)
          @rows = T.let((SLICE / Ear::STEP).round, Integer)
          theirs = (0...ear.size).step(@rows).map { |row| ear.names(row...row + @rows) }
          mine = names_in(moments)
          @path = T.let(path(mine, theirs: turned(theirs, to: mine)), T::Array[Integer])
        end

        # Seconds in the recording for seconds in the tab.
        sig { params(seconds: Float).returns(Float) }
        def time_of(seconds)
          slice = (seconds / SLICE).floor
          part = seconds / SLICE - slice
          (T.must(@path[slice.clamp(0, @path.size - 1)]) + part) * @rows * Ear::STEP
        end

        private

        sig { params(moments: Arranging::Oddities::Moments).returns(Names) }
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
