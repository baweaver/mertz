# typed: strict
# frozen_string_literal: true

module Mertz
  module Judging
    class Oddities
      # Stutters, sudden quick notes and dead space.
      class Rhythm < Search
        # Seconds. A repeat this quick can be a stutter.
        AGAIN = 0.42

        # A repeat that comes sooner than this share of the usual gap trips over the beat.
        SOONER = 0.7
        AROUND = 6

        # Moments on each side whose measures are compared, and the share of those measures that
        # have something at a place if it is a usual one.
        PLACES_NEARBY = 48
        USUAL_PLACE = 0.3

        STUTTER = 0.2
        OFF_BEAT = 0.45
        RARE_PLACE = 0.25

        # Quick notes are sudden if they take less than this share of the usual gap, where that
        # is at least so many seconds.
        SUDDEN = 0.5
        CALM = 0.24
        CLOSE_BY = 12
        LONGEST_BURST = 8
        BURST = 0.65

        # So many times in one place of the measure is a figure.
        FIGURE = 3

        # The furthest that a flourish moves from note to note, and a grace note to its goal.
        FLOURISH = T.let((1..9), T::Range[Integer])
        GRACE = T.let((1..2), T::Range[Integer])

        # Seconds without anything new, and without any sound.
        EMPTY = 0.55
        SILENT = 0.3

        # How many times the usual gap that is, and what else makes it dead.
        LONGER = 1.9
        LENGTH_COUNTS = 5
        DEAD = 0.2
        PER_LENGTH = 0.08
        NOTHING_RINGS = 0.25
        INSIDE_MEASURE = 0.15
        UNKNOWN = -0.12
        GOES_ON = 0.3
        A_REST = -1.0

        T::Sig::WithoutRuntime.sig { override.returns(T::Array[Oddity]) }
        def call = stutters + bursts + dead_space

        private

        T::Sig::WithoutRuntime.sig { returns(T::Array[Oddity]) }
        def stutters
          again = moments.each_index.map { |index| repeat?(index) }
          # Three in a row are meant, such as a tremolo or a drum.
          single = again.each_index.select { |index|
            again[index] && again.fetch(index - 1, false) != true && !(again[index + 1] && again[index + 2])
          }
          single.reject { |index| usual?(again, index) }.map do |index|
            sure = STUTTER + (off_beat?(index) ? OFF_BEAT : 0) + (rare_place?(index) ? RARE_PLACE : 0)
            oddity(:stutter, index, sure:)
          end
        end

        # Whether nothing new sounds.
        T::Sig::WithoutRuntime.sig { params(index: Integer).returns(T::Boolean) }
        def repeat?(index)
          return false if index.zero? || T.must(seconds[index - 1]) > AGAIN

          (moment(index).notes.map(&:pitch) - moment(index - 1).notes.map(&:pitch)).empty?
        end

        # A repeat that keeps the beat is accompaniment.
        T::Sig::WithoutRuntime.sig { params(index: Integer).returns(T::Boolean) }
        def off_beat?(index)
          near = T.must(moments[[index - AROUND - 1, 0].max..index + AROUND]).map(&:tick)
          gaps = near.each_cons(2).map { |one, other| (T.must(other) - T.must(one)).to_f }
          moment(index).tick - moment(index - 1).tick < SOONER * middle(gaps)
        end

        # Whether the measures nearby seldom have anything at this place.
        T::Sig::WithoutRuntime.sig { params(index: Integer).returns(T::Boolean) }
        def rare_place?(index)
          near = T.must(moments[[index - PLACES_NEARBY, 0].max..index + PLACES_NEARBY])
          place = place_of(moment(index))
          near.count { |one| (place_of(one) - place).abs <= 1 } < USUAL_PLACE *
            near.map { |one| one.measure.number }.uniq.size
        end

        T::Sig::WithoutRuntime.sig { params(moment: Moment).returns(Integer) }
        def place_of(moment) = moment.tick - moment.measure.start

        # Quick notes in a calm passage that aren't on their way anywhere.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Oddity]) }
        def bursts
          figures = quick_runs.map { |run| figure_at(run) }.tally
          odd = quick_runs.select { |run| figures.fetch(figure_at(run)) < FIGURE && lost?(run) }
          odd.map { |run| oddity(run.one? ? :hiccup : :burst, run.fetch(0), sure: BURST) }
        end

        # The moments that are too quick for the passage they are in, in runs.
        T::Sig::WithoutRuntime.sig { returns(T::Array[T::Array[Integer]]) }
        def quick_runs
          @quick_runs ||= T.let(
            quick.each_index.select { |index| quick[index] }.slice_when { |one, other| other > one + 1 }.to_a,
            T.nilable(T::Array[T::Array[Integer]])
          )
        end

        T::Sig::WithoutRuntime.sig { returns(T::Array[T::Boolean]) }
        def quick
          @quick ||= T.let(
            seconds.each_index.map { |index| sudden?(index) },
            T.nilable(T::Array[T::Boolean])
          )
        end

        # Whether a run is neither the way of this passage nor on its way to a goal.
        T::Sig::WithoutRuntime.sig { params(run: T::Array[Integer]).returns(T::Boolean) }
        def lost?(run)
          first, last = run.fetch(0), run.fetch(-1)
          run.size <= LONGEST_BURST && !usual?(quick, first) && !flourish?(first, last)
        end

        # Where in the measure quick notes come, and how many. What comes back is a figure.
        T::Sig::WithoutRuntime.sig { params(run: T::Array[Integer]).returns([Integer, Integer]) }
        def figure_at(run) = [place_of(moment(run.fetch(0))), run.size]

        T::Sig::WithoutRuntime.sig { params(index: Integer).returns(T::Boolean) }
        def sudden?(index)
          near = beside(seconds, index, reach: CLOSE_BY)
          near.size >= CLOSE_BY && middle(near) >= CALM && T.must(seconds[index]) < SUDDEN * middle(near)
        end

        # Quick notes that go one way, one at a time, to a longer one.
        T::Sig::WithoutRuntime.sig { params(first: Integer, last: Integer).returns(T::Boolean) }
        def flourish?(first, last)
          notes = T.must(moments[first..last + 1])
          return false if T.must(notes[0...-1]).drop(1).any? { |one| one.notes.size > 1 }

          ways = notes.each_cons(2).map { |one, other| step_between(T.must(one), T.must(other)) }
          far = first == last ? GRACE : FLOURISH
          ways.all? { |way| far.cover?(way) } || ways.all? { |way| far.cover?(-way) }
        end

        # The smallest move from a note of one moment to a note of another.
        T::Sig::WithoutRuntime.sig { params(one: Moment, other: Moment).returns(Integer) }
        def step_between(one, other)
          moves = other.notes.map(&:pitch).product(one.notes.map(&:pitch)).map { |to, from| to - from }
          moves.min_by(&:abs) || 0
        end

        # The music stops though it flows on both sides.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Oddity]) }
        def dead_space
          rings = T.let(0, Integer)
          seconds.each_index.filter_map do |index|
            rings = [rings, moment(index).notes.map(&:stop).max || 0].max
            near = beside(seconds, index, reach: LONGEST_BURST)
            next if near.size < LONGEST_BURST || T.must(seconds[index]) <= EMPTY

            sure = deadness(index, usual: middle(near), rings:)
            oddity(:dead_space, index, sure:) if sure
          end
        end

        T::Sig::WithoutRuntime.sig { params(index: Integer, usual: Float, rings: Integer).returns(T.nilable(Float)) }
        def deadness(index, usual:, rings:)
          here, following, gap = moment(index), moment(index + 1), T.must(seconds[index])
          silence = [following.tick - rings, 0].max.fdiv(following.tick - here.tick) * gap
          return if gap < LONGER * usual && silence < SILENT

          DEAD +
            PER_LENGTH *
            [gap / usual, LENGTH_COUNTS].min +
            (silence >= SILENT ? NOTHING_RINGS : 0) +
            # A phrase may end on a long note before a barline.
            (here.measure.number == following.measure.number ? INSIDE_MEASURE : 0) +
            rest_or_not(here.tick, following.tick)
        end

        # A rest is only dead space if the recording goes on.
        T::Sig::WithoutRuntime.sig { params(from: Integer, to: Integer).returns(Float) }
        def rest_or_not(from, to)
          known = witness or return UNKNOWN

          known.starts_between(from, to) >= 2 ? GOES_ON : A_REST
        end
      end
    end
  end
end
