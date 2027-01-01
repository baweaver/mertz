# typed: strict
# frozen_string_literal: true

module Mertz
  module Voices
    # Finds where the tune is in another hand, since what lies on top only repeats itself.
    #
    # In the middle of Grieg's Album Leaf, Op. 12, the left hand sings, and the right one strikes the same chord after
    # every beat. The highest note at each moment is that chord, which nobody would hum.
    #
    # A passage is judged as a whole, or the tune would jump between the hands from measure to measure. The limits come
    # from 54 pieces that were compared with their arrangements. Of 906 notes of the tune in passages that
    # reviewers found wrong, the highest at each moment were 456, and with this it is 775.
    class StillTop
      extend T::Sig

      # The share of the notes on top that have to come back after the same time, within a measure: in a whole
      # passage, and in each measure of it.
      STILL = 0.8
      HALF = 0.5

      # The share of the moves of a tune that are steps, and the most of those on top. With more there is a tune up there.
      STEPS = 0.3
      STEPS_ABOVE = 0.2

      # Semitones that are a step.
      STEP = 2

      # How many times a tune goes to another pitch in a measure. A bass moves less, and a running figure more.
      BUSY = T.let(2.2..10.0, T::Range[Float])

      # How many more pitches it has in a measure than what lies above it.
      RICHER = 0.75

      # How many notes the octave has that it goes through, or it is a trill or a bass that goes back and forth.
      DIFFERENT = 3

      # Semitones that a tune covers in a measure. What covers more is a broken chord.
      WIDEST = T.let(OCTAVE + 1, Integer)

      # Notes on top that are needed to say that they stand still, unless they are held.
      FEWEST = 4

      # In ticks: how much too early a held note may end.
      LOOSE = 6

      # One measure of a part, and what is struck above it.
      class Bar < T::Struct
        const :measure, Songs::Measure
        const :line, T::Array[Span]
        const :above, T::Array[Span]

        # The share of those that come back.
        const :still, Float
      end

      # When, and which part has the tune then.
      Passage = T.type_alias { [T::Range[Integer], Integer] }

      # parts are the hands or instruments, each in order of time.
      T::Sig::WithoutRuntime.sig { params(parts: T::Array[T::Array[Span]], measures: T::Array[Songs::Measure]).void }
      def initialize(parts, measures:)
        @parts = parts
        @measures = measures
      end

      # What the other parts play where one has the tune.
      T::Sig::WithoutRuntime.sig { returns(T::Set[Strike]) }
      def others
        found = call.flat_map { |time, index|
          own, rest = @parts.each_with_index.partition { |_, other| other == index }.map { |parts|
            parts.flat_map(&:first).filter_map { |start, _, pitch| [start, pitch] if time.cover?(start) }
          }
          rest.to_a - own.to_a
        }
        found.to_set
      end

      # Where a long passage doesn't do as a whole, the parts of it in which nearly all comes back may. Where two hands
      # have a tune at once, it is the one in the higher part.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Passage]) }
      def call
        found = @parts.each_index.flat_map { |index|
          runs = runs_in(bars(index), still: HALF).flat_map { |run| sings?(run) ? [run] : runs_in(run, still: STILL) }
          runs.select { |run| sings?(run) }.map { |run|
            [T.must(run.first).measure.start...T.must(run.last).measure.stop, index]
          }
        }
        found
          .each_with_index
          .reject { |(time, _), at| found.first(at).any? { |other, _| other.overlap?(time) } }
          .map(&:first)
      end

      private

      # Measures in a row in which so much comes back.
      T::Sig::WithoutRuntime.sig {
        params(bars: T::Array[T.nilable(Bar)], still: Float).returns(T::Array[T::Array[Bar]])
      }
      def runs_in(bars, still:)
        bars.chunk { |bar| (!bar.nil? && bar.still >= still) || nil }.map { |_, run| run.compact }
      end

      # Each measure of a part, or nil where it rests.
      T::Sig::WithoutRuntime.sig { params(index: Integer).returns(T::Array[T.nilable(Bar)]) }
      def bars(index)
        line = tops(@parts.fetch(index))
        others = @parts.each_with_index.reject { |_, other| other == index }.flat_map(&:first).sort
        over = tops(others)
        @measures.map do |measure|
          sung = inside(line, measure)
          next if sung.empty?

          above = inside(over, measure).select { |note| note.last > under(note, sung).last }
          still = above.empty? ? held(others, sung, measure:) : returning(above, over, measure:)
          Bar.new(measure:, line: sung, above:, still:)
        end
      end

      # The highest note at each moment.
      T::Sig::WithoutRuntime.sig { params(notes: T::Array[Span]).returns(T::Array[Span]) }
      def tops(notes) = notes.group_by(&:first).sort.map { |_, struck| T.must(struck.max_by(&:last)) }

      T::Sig::WithoutRuntime.sig { params(notes: T::Array[Span], measure: Songs::Measure).returns(T::Array[Span]) }
      def inside(notes, measure)
        first = notes.bsearch_index { |start, _, _| start >= measure.start } || notes.size
        last = notes.bsearch_index { |start, _, _| start >= measure.stop } || notes.size
        notes[first...last] || []
      end

      # The note of a line that goes with another one.
      T::Sig::WithoutRuntime.sig { params(note: Span, line: T::Array[Span]).returns(Span) }
      def under(note, line) = line.reverse_each.find { |start, _, _| start <= note.first } || line.fetch(0)

      # 1 if one note sounds above a whole measure, or 0.
      T::Sig::WithoutRuntime.sig {
        params(others: T::Array[Span], sung: T::Array[Span], measure: Songs::Measure).returns(Float)
      }
      def held(others, sung, measure:)
        highest = T.must(sung.map(&:last).max)
        found = others.any? { |start, stop, pitch|
          start <= measure.start && stop >= measure.stop - LOOSE && pitch > highest
        }
        found ? 1.0 : 0.0
      end

      # How many of these are there again after the same time, or were before.
      T::Sig::WithoutRuntime.sig {
        params(above: T::Array[Span], over: T::Array[Span], measure: Songs::Measure).returns(Float)
      }
      def returning(above, over, measure:)
        length = measure.stop - measure.start
        near = over.select { |start, _, _| start.between?(measure.start - length, measure.stop + length) }
        waits = above.flat_map { |start, _, pitch|
          same = near.filter_map { |other, _, high| (other - start).abs if high == pitch && other != start }
          same.uniq.select { |wait| wait <= length }
        }
        (waits.tally.values.max || 0).fdiv(above.size)
      end

      # Whether a part has a tune there: it moves by step and stays near, and what lies above it doesn't sing.
      T::Sig::WithoutRuntime.sig { params(run: T::Array[Bar]).returns(T::Boolean) }
      def sings?(run)
        lines = run.map { |bar| bar.line.map(&:last) }
        richer = mean(lines) { |line| line.uniq.size } - mean(run) { |bar| bar.above.uniq(&:last).size }
        still?(run) && richer >= RICHER && singable?(lines) && steps(run.flat_map(&:line)) >= STEPS
      end

      # Whether what lies above only repeats, for long enough to tell. Chords with rests between them don't sing, though
      # they may move by step.
      T::Sig::WithoutRuntime.sig { params(run: T::Array[Bar]).returns(T::Boolean) }
      def still?(run)
        above = run.flat_map(&:above)
        long = run.size > 1 && (above.size >= FEWEST || run.any? { |bar| bar.above.empty? })
        long &&
          run.sum(&:still) >= STILL *
          run.size &&
          steps(above) { |one, other| other.first - one[1] <= LOOSE } <= STEPS_ABOVE
      end

      # Whether it has enough notes, and not too far apart.
      T::Sig::WithoutRuntime.sig { params(lines: T::Array[T::Array[Integer]]).returns(T::Boolean) }
      def singable?(lines)
        BUSY.cover?(mean(lines) { |line| line.chunk(&:itself).count }) &&
          mean(lines) { |line| T.must(line.max) - T.must(line.min) } < WIDEST &&
          lines.flatten.map { |pitch| pitch % OCTAVE }.uniq.size >= DIFFERENT
      end

      # The share of the moves of a line that are steps, or of those that count.
      T::Sig::WithoutRuntime.sig {
        params(line: T::Array[Span], counts: T.nilable(T.proc.params(one: Span, other: Span).returns(T::Boolean)))
          .returns(Float)
      }
      def steps(line, &counts)
        moves = Common::Neighbors.in(line)
        found = moves.count { |one, other|
          (other.last - one.last).abs.between?(1, STEP) && (counts.nil? || counts.call(one, other))
        }
        moves.empty? ? 0.0 : found.fdiv(moves.size)
      end

      T::Sig::WithoutRuntime.sig do
        type_parameters(:Line)
          .params(
            lines: T::Array[T.type_parameter(:Line)],
            count: T.proc.params(line: T.type_parameter(:Line)).returns(Integer)
          )
          .returns(Float)
      end
      def mean(lines, &count) = lines.sum(&count).fdiv(lines.size)
    end
  end
end
