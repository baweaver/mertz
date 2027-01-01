# typed: strict
# frozen_string_literal: true

module Mertz
  module Scanning
    # Finds when the notes of a voice start. The second model says how likely each moment is for each note, and by itself
    # that doesn't add up. This is the likeliest way in which every note starts where the last one ends, or nearly every
    # one: a note may have been missed, or two voices taken for one. It is Viterbi's algorithm over 48ths of a quarter note.
    class Rhythm
      extend T::Sig

      TICKS = 48

      # Quarter notes that the model counts to.
      BEATS = 16

      # A beat more than the bar has, for notes that don't fit into it.
      BEYOND = 1

      # How likely it is that something is missing, that two notes overlap or start together, and that a note is past the
      # end of its bar.
      MISSING = T.let(Math.log(0.02), Float)
      OVERLAPPING = T.let(Math.log(0.02), Float)
      TOGETHER = T.let(Math.log(0.05), Float)
      OUTSIDE = T.let(Math.log(0.01), Float)

      # What the model says about when notes start counts for this much if it took triplets for something else.
      DOUBTFUL = 0.1

      IMPOSSIBLE = -1e18
      LEAST = 1e-6

      TRIPLET = T.let([3, 2].freeze, T::Array[Integer])

      # How a note may follow the last one: what it adds up to, where that one started, and the tuplet it was in.
      class Step < T::Struct
        const :totals, T::Array[Float]
        const :origins, T::Array[Integer]
        const :tuplets, T::Array[T.nilable(T::Array[Integer])]
      end

      # Where each note starts, in quarter notes, and which tuplet it is in. The higher the total, the better the notes
      # fit into the bar.
      class Result < T::Struct
        const :starts, T::Array[Rational]
        const :tuplets, T::Array[T.nilable(T::Array[Integer])]
        const :total, Float
      end

      # length is the bar's in quarter notes. alone says that no two of the notes can overlap. triplets is the length of
      # the notes that are triplets for sure, though nothing says so.
      T::Sig::WithoutRuntime.sig {
        params(events: T::Array[Event], length: Rational, alone: T::Boolean, triplets: T.nilable(Rational)).void
      }
      def initialize(events, length:, alone:, triplets: nil)
        @events = events
        @triplets = triplets
        @end = T.let((length * TICKS).to_i, Integer)
        @size = T.let([@end + BEYOND * TICKS, BEATS * TICKS].min, Integer)
        @alone = alone
      end

      T::Sig::WithoutRuntime.sig { returns(Result) }
      def call
        steps = T.let([], T::Array[Step])
        totals = @events.each_cons(2).reduce(starts_of(T.must(@events.first))) { |last, (event, following)|
          steps << follow(last, event: T.must(event))
          T.must(steps.last).totals.zip(starts_of(T.must(following))).map { |one, other| one + T.must(other) }
        }
        trace(steps, totals: ended(totals))
      end

      private

      # How likely it is for a note to start at each moment.
      T::Sig::WithoutRuntime.sig { params(event: Event).returns(T::Array[Float]) }
      def starts_of(event)
        beats, parts = [event.reading.chances.beats, event.reading.chances.parts].map { |odds|
          odds.map { |one| Math.log([one, LEAST].max) }
        }
        weight = @triplets ? DOUBTFUL : 1
        Array.new(@size) do |tick|
          weight *
            (T.must(T.must(beats)[tick / TICKS]) + T.must(T.must(parts)[tick % TICKS])) +
            (tick < @end ? 0 : OUTSIDE)
        end
      end

      # The tuplets that a note may be in, with how many ticks it lasts then and how likely that is.
      T::Sig::WithoutRuntime.sig {
        params(event: Event).returns(T::Array[[T.nilable(T::Array[Integer]), Integer, Float]])
      }
      def lengths(event)
        return [[TRIPLET, (event.length(TRIPLET) * TICKS).to_i, 0.0]] if @triplets && event.length(nil) == @triplets

        [nil, TRIPLET, event.reading.tuplet].uniq.filter_map do |tuplet|
          ticks = event.length(tuplet) * TICKS
          odds = event.reading.chances.tuplets[tuplet ? T.must(Vocabulary::TUPLETS.index(tuplet)) : 0].to_f
          [tuplet, ticks.to_i, Math.log([odds, LEAST].max)] if ticks.denominator == 1 && ticks < @size
        end
      end

      # The best way to get to each moment from the note before it.
      T::Sig::WithoutRuntime.sig { params(last: T::Array[Float], event: Event).returns(Step) }
      def follow(last, event:)
        step = Step.new(totals: [IMPOSSIBLE] * @size, origins: [0] * @size, tuplets: [nil] * @size)
        before, after = best_before(last), best_after(last)
        lengths(event).each do |tuplet, ticks, odds|
          @size.times do |tick|
            total, origin = arrive(tick, ticks:, last:, before:, after:)
            next if total + odds <= T.must(step.totals[tick])

            step.totals[tick], step.origins[tick], step.tuplets[tick] = total + odds, origin, tuplet
          end
        end

        step
      end

      # What it adds up to at a moment, and where the note before it started.
      T::Sig::WithoutRuntime.sig do
        params(
          tick: Integer,
          ticks: Integer,
          last: T::Array[Float],
          before: T::Array[Integer],
          after: T::Array[Integer]
        )
          .returns([Float, Integer])
      end
      def arrive(tick, ticks:, last:, before:, after:)
        total, origin = IMPOSSIBLE, 0
        exact = tick - ticks
        total, origin = T.must(last[exact]), exact if exact >= 0
        if exact.positive?
          gap = T.must(before[exact - 1])
          total, origin = T.must(last[gap]) + MISSING, gap if T.must(last[gap]) + MISSING > total
        end

        return [total, origin] if @alone

        over = T.must(after[[exact + 1, 0].max])
        total, origin = T.must(last[over]) + OVERLAPPING, over if T.must(last[over]) + OVERLAPPING > total
        total, origin = T.must(last[tick]) + TOGETHER, tick if T.must(last[tick]) + TOGETHER > total
        [total, origin]
      end

      # For each moment, the best one until then.
      T::Sig::WithoutRuntime.sig { params(totals: T::Array[Float]).returns(T::Array[Integer]) }
      def best_before(totals)
        best = 0
        totals.each_index.map { |tick| best = T.must(totals[tick]) >= T.must(totals[best]) ? tick : best }
      end

      # For each moment, the best one from there on.
      T::Sig::WithoutRuntime.sig { params(totals: T::Array[Float]).returns(T::Array[Integer]) }
      def best_after(totals)
        best = totals.size - 1
        found = totals.each_index.reverse_each.map { |tick|
          best = T.must(totals[tick]) >= T.must(totals[best]) ? tick : best
        }
        found.reverse
      end

      T::Sig::WithoutRuntime.sig { returns(T.nilable(T::Array[Integer])) }
      def last_tuplet
        event = T.must(@events.last)
        @triplets && event.length(nil) == @triplets ? TRIPLET : event.tuplet
      end

      # The last note may not go past the end.
      T::Sig::WithoutRuntime.sig { params(totals: T::Array[Float]).returns(T::Array[Float]) }
      def ended(totals)
        ticks = (T.must(@events.last).length(last_tuplet) * TICKS).to_i
        totals.each_with_index.map { |total, tick| tick + ticks > @end ? total + OUTSIDE : total }
      end

      # Back from the best end to the beginning.
      T::Sig::WithoutRuntime.sig { params(steps: T::Array[Step], totals: T::Array[Float]).returns(Result) }
      def trace(steps, totals:)
        tick = T.must(totals.each_index.max_by { |index| T.must(totals[index]) })
        # Time that is left over means that something was missed, which says something about the meter.
        rest = tick + T.must(@events.last).length(last_tuplet) * TICKS < @end ? MISSING : 0
        total = T.must(totals[tick]) + rest
        ticks, tuplets = [tick], [last_tuplet]
        steps.reverse_each do |step|
          tuplets << step.tuplets[tick]
          ticks << (tick = T.must(step.origins[tick]))
        end

        Result.new(starts: ticks.reverse.map { |one| Rational(one, TICKS) }, tuplets: tuplets.reverse, total:)
      end
    end
  end
end
