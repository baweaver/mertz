# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Recurring
      # Lets measures that are alike vouch for each other. Music says the same thing again and again, and
      # a recording is heard anew each time, so a pattern that comes back ten times comes out in ten ways.
      # What was heard in all of them together is surer than in any one.
      #
      # Measures are compared by everything that was heard in them, faint or not, in any key, and next to
      # their neighbors, since what comes back is a phrase. Nothing here knows that phrases have four or
      # eight measures, but most of the best matches are that far apart.
      #
      # Nakamura and Yoshii found that to know what repeats helps to write down a rhythm.
      # https://arxiv.org/abs/1908.06969
      class Repeats
        extend T::Sig

        # How surely a note was heard, from 0 to 1, and what it is a note of.
        class Mark < T::Struct
          const :sure, Float
          const :note, T.nilable(Sections::Struck)
        end

        # Ticks from the barline, and a pitch.
        Place = T.type_alias { [Integer, Integer] }
        Bar = T.type_alias { T::Hash[Place, Mark] }

        # Another measure: how alike it is, how many semitones it has to go up, and which one it is.
        Partner = T.type_alias { [Float, Integer, Integer] }

        # From here on a mark is a note, and anything below is only a trace of one.
        HEARD = 0.3
        FAINT = 0.08

        # A note this sure stays whatever the others say. One without a trace needs them to be this sure of
        # it, and there have to be so many.
        SURE = 0.75
        MISSED = 0.5
        FEWEST = 2

        # What a measure itself counts for next to a partner that is just the same.
        OWN = 0.8
        MOST = 6

        # Partners are among the most alike tenth of all pairs, if that is in this range. Where much comes
        # back, a tenth of them are the same, and a measure that was heard badly isn't.
        CLOSEST = 0.9
        ALIKE = T.let((0.3..0.7), T::Range[Float])

        # Measures around both that have to be alike too, and nearly as much.
        AROUND = T.let((-1..2), T::Range[Integer])
        NEARLY = 0.95

        # Semitones to look away for the same thing in another key, and how much more alike it has to be.
        KEYS = T.let((-12..12), T::Range[Integer])
        CLEARER = 0.05

        # bars are measures of the lengths given.
        T::Sig::WithoutRuntime.sig { params(bars: T::Array[Bar], lengths: T::Array[Integer]).void }
        def initialize(bars, lengths:)
          @bars = bars
          @lengths = lengths
          @sizes = T.let(
            bars.map { |bar| Math.sqrt(bar.values.sum(0.0) { |mark| mark.sure * mark.sure }) },
            T::Array[Float]
          )
          @pairs = T.let(paired, T::Array[T::Array[[Float, Integer]]])
        end

        # The notes of every measure.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Bar]) }
        def call
          @call ||= T.let(
            @bars.each_with_index.map { |bar, index| judged(bar, partners: partners(index)) },
            T.nilable(T::Array[Bar])
          )
        end

        # Those that are most alike.
        T::Sig::WithoutRuntime.sig { params(index: Integer).returns(T::Array[Partner]) }
        def partners(index)
          near = @bars.each_index.select { |other| other != index && alike(index, other) >= least }
          best = near.map { |other| [around(index, other), other] }.max_by(MOST) { |worth, other| [worth, -other] }
          best.select { |worth, _| worth >= NEARLY * least }.map { |_, other|
            likeness, up = pair(index, other)
            [likeness, up, other]
          }
        end

        # How alike two measures are, from 0 to 1.
        T::Sig::WithoutRuntime.sig { params(one: Integer, other: Integer).returns(Float) }
        def alike(one, other) = pair(one, other).first

        # How many semitones the other one has to go up to be like the first.
        T::Sig::WithoutRuntime.sig { params(one: Integer, other: Integer).returns(Integer) }
        def up(one, other) = one == other ? 0 : pair(one, other).last

        # How alike the measures around two are, on average.
        T::Sig::WithoutRuntime.sig { params(one: Integer, other: Integer).returns(Float) }
        def around(one, other)
          both = AROUND.map { |by| [one + by, other + by] }.select { |pair|
            pair.all? { |at| at.between?(0, @bars.size - 1) }
          }
          both.sum(0.0) { |mine, theirs| alike(mine, theirs) } / both.size
        end

        private

        T::Sig::WithoutRuntime.sig { params(one: Integer, other: Integer).returns([Float, Integer]) }
        def pair(one, other)
          likeness, up = T.must(@pairs[[one, other].max])[[one, other].min] || [0.0, 0]
          [likeness, one > other ? up : -up]
        end

        # How alike a partner has to be in this piece.
        T::Sig::WithoutRuntime.sig { returns(Float) }
        def least
          @least ||= T.let(
            begin
              all = @pairs.flat_map { |row| row.map(&:first) }.select(&:positive?).sort
              (all[(CLOSEST * (all.size - 1)).round] || 1.0).clamp(ALIKE.begin, ALIKE.end)
            end,
            T.nilable(Float)
          )
        end

        # For every measure those before it, as how alike they are and how far this one is above them.
        T::Sig::WithoutRuntime.sig { returns(T::Array[T::Array[[Float, Integer]]]) }
        def paired
          heights = @bars.map { |bar| heights_of(bar) }
          @bars.each_index.map do |one|
            (0...one).map do |other|
              next [0.0, 0] if @lengths[one] != @lengths[other]

              compared(one, other, heights:)
            end
          end
        end

        T::Sig::WithoutRuntime.sig do
          params(one: Integer, other: Integer, heights: T::Array[T::Hash[Integer, Float]]).returns([Float, Integer])
        end
        def compared(one, other, heights:)
          plain = cosine(one, other, up: 0)
          up = KEYS.max_by { |by| [shared(T.must(heights[one]), T.must(heights[other]), up: by), -by.abs] }.to_i
          return [plain, 0] if up.zero?

          moved = cosine(one, other, up:)
          moved > plain + CLEARER ? [moved, up] : [plain, 0]
        end

        # Pitch => how much of it there is.
        T::Sig::WithoutRuntime.sig { params(bar: Bar).returns(T::Hash[Integer, Float]) }
        def heights_of(bar)
          bar.each_with_object(Hash.new(0.0)) { |((_, pitch), mark), heights| heights[pitch] += mark.sure }
        end

        T::Sig::WithoutRuntime.sig {
          params(mine: T::Hash[Integer, Float], theirs: T::Hash[Integer, Float], up: Integer).returns(Float)
        }
        def shared(mine, theirs, up:) = theirs.sum(0.0) { |pitch, much| much * mine[pitch + up].to_f }

        # 1 for the same, and 0 for nothing in common.
        T::Sig::WithoutRuntime.sig { params(one: Integer, other: Integer, up: Integer).returns(Float) }
        def cosine(one, other, up:)
          size = T.must(@sizes[one]) * T.must(@sizes[other])
          return 0.0 if size.zero?

          mine = T.must(@bars[one])
          both = T.must(@bars[other]).sum(0.0) { |(place, pitch), mark|
            mark.sure * (mine[[place, pitch + up]]&.sure || 0.0)
          }
          both / size
        end

        T::Sig::WithoutRuntime.sig { params(bar: Bar, partners: T::Array[Partner]).returns(Bar) }
        def judged(bar, partners:)
          return bar.select { |_, mark| mark.sure >= HEARD } if partners.empty?

          together(bar, partners:).each_with_object({}) do |(place, sure), found|
            mark = bar[place] || Mark.new(sure: 0.0)
            next unless note?(mark, sure:, partners:)

            found[place] = mark.with(sure: [mark.sure, sure, HEARD].max)
          end
        end

        T::Sig::WithoutRuntime.sig { params(mark: Mark, sure: Float, partners: T::Array[Partner]).returns(T::Boolean) }
        def note?(mark, sure:, partners:)
          return true if mark.sure >= SURE

          mark.sure >= FAINT ? sure >= HEARD : sure >= MISSED && partners.size >= FEWEST
        end

        # How sure all of them are together.
        T::Sig::WithoutRuntime.sig { params(bar: Bar, partners: T::Array[Partner]).returns(T::Hash[Place, Float]) }
        def together(bar, partners:)
          total = OWN + partners.sum(0.0, &:first)
          sure = Hash.new(0.0)
          bar.each { |place, mark| sure[place] += OWN * mark.sure / total }
          partners.each do |likeness, up, other|
            T.must(@bars[other]).each { |(place, pitch), mark|
              sure[[place, pitch + up]] += likeness * mark.sure / total
            }
          end

          sure
        end
      end
    end
  end
end
