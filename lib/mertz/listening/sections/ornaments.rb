# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Sections
      # Notes that are quicker than the pulse, where every note is certain. One by one they would go to the nearest
      # step, which tears a rolled chord apart and puts two notes of a turn on top of each other.
      #
      # A figure that runs on is no chord, however quick. In twelve written pieces, which have hardly a rolled chord, that
      # leaves 43 of 4,731 notes where these rules move one by more than 0.06 seconds.
      class Ornaments
        extend T::Sig

        # A rolled chord goes up from below this note, each of its notes at most so many seconds after the last. All of
        # it takes no longer than this.
        HIGH = 72
        SOON = 0.125
        LONGEST = 0.4

        # The seconds that a turn takes up to the note after it, and how far away its middle note is.
        TURN = T.let((0.28..0.42), T::Range[Float])
        NEIGHBOR = T.let((1..2), T::Range[Integer])

        # Notes in a turn, and its shortest step in seconds. Two notes that are closer are struck together.
        TURNS = 3
        APART = 0.05

        # Seconds and a pitch.
        Start = T.type_alias { [Float, Integer] }

        T::Sig::WithoutRuntime.sig { params(starts: T::Array[Start], grid: Timing::Grid).void }
        def initialize(starts, grid:)
          @starts = T.let(starts.sort, T::Array[Start])
          @grid = grid
        end

        # Where they belong on the pulse.
        T::Sig::WithoutRuntime.sig { returns(T::Hash[Start, Float]) }
        def places
          @places ||= T.let(rolled.merge(turned), T.nilable(T::Hash[Start, Float]))
        end

        private

        T::Sig::WithoutRuntime.sig { returns(T::Hash[Start, Float]) }
        def rolled
          low = @starts.select { |_, pitch| pitch < HIGH }
          chains = low.slice_when { |one, other| other.last <= one.last || other.first - one.first > SOON }
          chains.each_with_object({}) do |chain, found|
            first, last = chain.fetch(0), chain.fetch(-1)
            next if chain.one? || last.first - first.first > LONGEST || goes_on?(first, last)

            chain.each { |start| found[start] = step_of(last) }
          end
        end

        # Whether other notes come as quickly before it or after it, as in a figure that runs on.
        T::Sig::WithoutRuntime.sig { params(first: Start, last: Start).returns(T::Boolean) }
        def goes_on?(first, last)
          around = (first.first - SOON..last.first + SOON)
          from = @starts.bsearch_index { |time, _| time >= around.begin } || 0
          near = @starts.drop(from).take_while { |time, _| time <= around.end }
          near.any? { |time, _| time < first.first - APART || time > last.first + APART }
        end

        # One note, its neighbor above and the first again, evenly up to the next note.
        T::Sig::WithoutRuntime.sig { returns(T::Hash[Start, Float]) }
        def turned
          moments = @starts.slice_when { |one, other| other.first - one.first > APART }.map { |struck|
            struck.fetch(-1)
          }
          moments.each_cons(TURNS + 1).with_object({}) do |four, found|
            turn, goal = four.first(TURNS), four.fetch(-1)
            next unless turn?(turn, goal:)

            from = step_of(turn.fetch(0))
            steps = [step_of(goal) - from, 1.0].max
            turn.each_with_index { |start, index| found[start] = from + index * steps / TURNS }
          end
        end

        T::Sig::WithoutRuntime.sig { params(turn: T::Array[Start], goal: Start).returns(T::Boolean) }
        def turn?(turn, goal:)
          one, two, three = turn.map(&:last)
          one == three && NEIGHBOR.cover?(two.to_i - one.to_i) && TURN.cover?(goal.first - turn.fetch(0).first)
        end

        T::Sig::WithoutRuntime.sig { params(start: Start).returns(Float) }
        def step_of(start) = @grid.step_at(start.first).round.to_f
      end
    end
  end
end
