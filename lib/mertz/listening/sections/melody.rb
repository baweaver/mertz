# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Sections
      # Follows the tune: the line that is loud and high and moves in small steps, one note at a
      # time.
      class Melody
        extend T::Sig

        # A tune doesn't go lower than this.
        LOWEST = 57

        # What makes a note part of the tune: how strongly it starts and sounds, every semitone
        # of height, and being the highest.
        ONSET = 0.5
        LOUDNESS = 0.9
        HEIGHT = 0.014
        HIGHEST = 0.25

        # What it is worth to be in a figure that comes back, once the tune is smoothed.
        KNOWN = 0.4

        # What a note has to be worth to be in it at all.
        LEAST = 0.62

        # Semitones that cost nothing, and what each further one does, up to a limit.
        SMALL = 4
        LEAP = 0.035
        FURTHEST = 0.5

        # Ways that are followed at once.
        WAYS = 10

        # A note after what came before it, which shares its beginning with other ways.
        class Way < T::Struct
          const :total, Float
          const :note, T.nilable(Struck)
          const :before, T.nilable(Way)
        end

        # smooth is from 0 to 1. The smoother, the more a leap costs, until a tune moves as those
        # do that people write. It is no truer that way: two recordings of a song agree less on it.
        SMOOTH_SMALL = 2
        SMOOTH_LEAP = 0.1
        SMOOTH_FURTHEST = 0.8

        # Notes in a figure, and how often it has to come back to be what the song is known by. Such
        # a figure stays in the tune however it leaps.
        FIGURE = 4
        COMES_BACK = 3

        sig { params(notes: T::Array[Struck], smooth: Float).returns(T::Array[Struck]) }
        def self.in(notes, smooth: 0.0)
          line = new(notes).call
          smooth.zero? ? line : new(notes, smooth:, known: figures(line)).call
        end

        # The notes of a tune that are in figures that come back, wherever they are played.
        sig { params(line: T::Array[Struck]).returns(T::Set[Struck]) }
        def self.figures(line)
          all = line.each_cons(FIGURE).to_a
          names = all.map { |figure| figure.map { |note| note.pitch % OCTAVE } }
          times = names.tally
          known = all.zip(names).select { |_, name|
            times.fetch(T.must(name)) >= COMES_BACK && T.must(name).uniq.size > 1
          }
          known.flat_map(&:first).to_set
        end

        sig { params(notes: T::Array[Struck], smooth: Float, known: T::Set[Struck]).void }
        def initialize(notes, smooth: 0.0, known: Set.new)
          @known = known
          @small = T.let(SMALL + (SMOOTH_SMALL - SMALL) * smooth, Float)
          @leap = T.let(LEAP + (SMOOTH_LEAP - LEAP) * smooth, Float)
          @furthest = T.let(FURTHEST + (SMOOTH_FURTHEST - FURTHEST) * smooth, Float)
          @moments = T.let(notes.group_by(&:at).sort.map(&:last), T::Array[T::Array[Struck]])
        end

        sig { returns(T::Array[Struck]) }
        def call
          ways = T.let([Way.new(total: 0.0)], T::Array[Way])
          @moments.each { |notes| ways = onward(ways, notes:) }
          line = T.let([], T::Array[Struck])
          way = T.let(ways.max_by(&:total), T.nilable(Way))
          while way
            line << T.must(way.note) if way.note
            way = way.before
          end

          line.reverse
        end

        private

        # A tune may also wait, and go on later from where it was.
        sig { params(ways: T::Array[Way], notes: T::Array[Struck]).returns(T::Array[Way]) }
        def onward(ways, notes:)
          top = notes.map(&:pitch).max
          longer = candidates(notes).map { |note|
            before = T.must(ways.max_by { |way| way.total - leap(way.note, note) })
            total = before.total - leap(before.note, note) + worth(note, top: note.pitch == top)
            Way.new(total:, note:, before:)
          }
          best = [*longer, *ways].sort_by { |way| -way.total }
          best.uniq { |way| way.note&.pitch }.first(WAYS)
        end

        # Of an octave struck together, the ear follows the upper note.
        sig { params(notes: T::Array[Struck]).returns(T::Array[Struck]) }
        def candidates(notes)
          pitches = notes.map(&:pitch)
          notes.select { |note| note.pitch >= LOWEST && !pitches.include?(note.pitch + OCTAVE) }
        end

        sig { params(note: Struck, top: T::Boolean).returns(Float) }
        def worth(note, top:)
          ONSET *
            note.onset +
            LOUDNESS *
            note.loudness +
            HEIGHT *
            (note.pitch - LOWEST) +
            (top ? HIGHEST : 0.0) +
            (@known.include?(note) ? KNOWN : 0.0) -
            LEAST
        end

        sig { params(from: T.nilable(Struck), to: Struck).returns(Float) }
        def leap(from, to)
          return 0.0 if from.nil? || (@known.include?(from) && @known.include?(to))

          (@leap * [(to.pitch - from.pitch).abs - @small, 0.0].max).clamp(0.0, @furthest)
        end
      end
    end
  end
end
