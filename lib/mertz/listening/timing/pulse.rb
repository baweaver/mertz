# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Timing
      # Finds the shortest steady step of a recording and every place it falls, though it may
      # change on the way. A song can be several pieces of music in a row, so one tempo for
      # all of it is wrong for most of it.
      class Pulse
        extend T::Sig

        # Seconds: the steps to try, how much is looked at together, and how often. The longest is
        # a little more than twice the shortest, so that every pulse has a step among them.
        LENGTHS = T.let((140..295).map { |length| length / 1000.0 }.freeze, T::Array[Float])
        WINDOW = 9.0
        HOP = 1.5

        # What it costs to go to any other step, or to drift to one nearby, for each part that
        # it differs by. A step can drift by so many places in LENGTHS at a time.
        CHANGE = 1.0
        DRIFT = 6.0
        FURTHEST = 4

        # Steps that differ by a larger part than this are another section.
        ANOTHER = 0.045
        FEWEST = 9

        # Another speed goes on for at least so many seconds. In 113 recordings that keep to one, there was none.
        LASTING = 8.0

        # How strictly the steps keep to their length, and the shortest and longest of them.
        STRICTNESS = 60.0
        SPREAD = T.let((0.6..1.5), T::Range[Float])

        # One loud chord shouldn't count for more than so many average moments.
        LOUDEST = 4.0

        # This much has to start for the music to have begun.
        SOUND = 0.5

        # The last step falls in this many seconds.
        ENDING = 0.4

        # A run of steps with about the same length. from and to are places among all steps.
        class Section < T::Struct
          const :from, Integer
          const :to, Integer
          const :length, Float
        end

        # The score up to a place, and the place before it.
        Path = T.type_alias { [Float, T.nilable(Integer)] }

        T::Sig::WithoutRuntime.sig { params(ear: Sections::Ear).void }
        def initialize(ear)
          @activity = T.let(ear.activity, T::Array[Float])
        end

        # When each step falls, in seconds, from the first sound on.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Float]) }
        def times
          @times ||= T.let(
            followed(path).map { |row| row * Sections::Ear::STEP }.drop_while { |time| time < opening },
            T.nilable(T::Array[Float])
          )
        end

        T::Sig::WithoutRuntime.sig { returns(T::Array[Section]) }
        def sections
          edges = [0, *changes, times.size].uniq
          found = edges.each_cons(2).map { |from, to| section(from: T.must(from), to: T.must(to)) }
          found.select { |section| section.to - section.from >= FEWEST }
        end

        # Whether the music goes on at another speed somewhere, so that one tempo is wrong for a part of it.
        T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
        def changes? = sections.count { |section| (section.to - section.from) * section.length >= LASTING } > 1

        private

        # Half a step before the music starts.
        T::Sig::WithoutRuntime.sig { returns(Float) }
        def opening
          first = @activity.index { |value| value >= SOUND } || 0
          first * Sections::Ear::STEP - T.must(LENGTHS.first) / 2
        end

        T::Sig::WithoutRuntime.sig { params(from: Integer, to: Integer).returns(Section) }
        def section(from:, to:)
          last = to - 1
          # Single steps are rounded to a frame, but not all of them together.
          length = (T.must(times[last]) - T.must(times[from])) / [last - from, 1].max
          Section.new(from:, to:, length:)
        end

        # The steps at which another section starts.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
        def changes
          pairs = lengths.each_cons(2).with_index(1).select { |(one, other), _|
            (T.must(other) / T.must(one) - 1).abs > ANOTHER
          }
          pairs.map { |_, index|
            at = index * HOP + (WINDOW - HOP) / 2
            times.index { |time| time >= at } || times.size
          }
        end

        # The step in every window, changing as seldom as the music allows.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Float]) }
        def lengths
          @lengths ||= T.let(
            begin
              rows = fits
              paths = T.let([T.must(rows.first).map { |fit| [fit, nil] }], T::Array[T::Array[Path]])
              rows.drop(1).each { |row| paths << onward(T.must(paths.last), row:) }
              back(paths).map { |index| T.must(LENGTHS[index]) }
            end,
            T.nilable(T::Array[Float])
          )
        end

        # How well every length fits each window, from 0 to 1.
        T::Sig::WithoutRuntime.sig { returns(T::Array[T::Array[Float]]) }
        def fits
          size = (WINDOW / Sections::Ear::STEP).round
          last = [@activity.size * Sections::Ear::STEP - WINDOW, 0.0].max
          (0.0..last).step(HOP).map do |from|
            struck = T.must(@activity[(from / Sections::Ear::STEP).round, size]).each_with_index
            struck = struck.reject { |value, _| value.zero? }
            LENGTHS.map { |length| fit(struck, length:) }
          end
        end

        # Turns the window into a circle that is one step around, and sees whether its notes
        # gather on one side.
        T::Sig::WithoutRuntime.sig { params(struck: T::Array[[Float, Integer]], length: Float).returns(Float) }
        def fit(struck, length:)
          turn = 2 * Math::PI * Sections::Ear::STEP / length
          across = struck.sum(0.0) { |value, row| value * Math.cos(turn * row) }
          along = struck.sum(0.0) { |value, row| value * Math.sin(turn * row) }
          total = struck.sum(0.0, &:first)
          total.zero? ? 0.0 : Math.hypot(across, along) / total
        end

        T::Sig::WithoutRuntime.sig { params(before: T::Array[Path], row: T::Array[Float]).returns(T::Array[Path]) }
        def onward(before, row:)
          best = T.must(before.each_index.max_by { |index| T.must(before[index]).first })
          row.each_with_index.map do |fit, index|
            near = ([index - FURTHEST, 0].max..[index + FURTHEST, row.size - 1].min)
            drifted = near.map { |other| [T.must(before[other]).first - drift(other, index), other] }
            total, from = T.must([*drifted, [T.must(before[best]).first - CHANGE, best]].max_by(&:first))
            [total + fit, from]
          end
        end

        T::Sig::WithoutRuntime.sig { params(from: Integer, to: Integer).returns(Float) }
        def drift(from, to) = DRIFT * (T.must(LENGTHS[to]) / T.must(LENGTHS[from]) - 1).abs

        T::Sig::WithoutRuntime.sig { params(paths: T::Array[T::Array[Path]]).returns(T::Array[Integer]) }
        def back(paths)
          last = T.must(paths.last)
          at = T.let(last.each_index.max_by { |index| T.must(last[index]).first }, T.nilable(Integer))
          paths
            .reverse
            .map { |row|
              here = T.must(at)
              at = T.must(row[here]).last
              here
            }
            .reverse
        end

        # The best way to every frame, a step at a time.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Path]) }
        def path
          smooth = smoothed
          mean = [smooth.sum / smooth.size, Float::EPSILON].max
          found = T.let([], T::Array[Path])
          smooth.each_with_index do |value, row|
            before = step_before(row, found:)
            found << [[value / mean, LOUDEST].min + (before ? before.first : 0.0), before&.last]
          end

          found
        end

        T::Sig::WithoutRuntime.sig { returns(T::Array[Float]) }
        def smoothed
          padded = [0.0, *@activity, 0.0]
          padded.each_cons(3).map { |before, here, after|
            (T.must(before) + 2 * T.must(here) + T.must(after)) / 4
          }
        end

        T::Sig::WithoutRuntime.sig { params(row: Integer, found: T::Array[Path]).returns(T.nilable(Path)) }
        def step_before(row, found:)
          window = ((row * Sections::Ear::STEP - WINDOW / 2) / HOP).round.clamp(0, lengths.size - 1)
          length = T.must(lengths[window]) / Sections::Ear::STEP
          earliest, latest = (row - SPREAD.end * length).round, (row - SPREAD.begin * length).round
          return if latest.negative?

          ([earliest, 0].max..latest)
            .map { |other|
              [T.must(found[other]).first - STRICTNESS * Math.log((row - other) / length) ** 2, other]
            }
            .max_by(&:first)
        end

        T::Sig::WithoutRuntime.sig { params(path: T::Array[Path]).returns(T::Array[Integer]) }
        def followed(path)
          ending = ([path.size - (ENDING / Sections::Ear::STEP).round, 0].max...path.size)
          at = T.let(ending.max_by { |row| T.must(path[row]).first }, T.nilable(Integer))
          rows = T.let([], T::Array[Integer])
          while at
            rows << at
            at = T.must(path[at]).last
          end

          rows.reverse
        end
      end
    end
  end
end
