# typed: strict
# frozen_string_literal: true

module Mertz
  module Voices
    # Finds the tune in a heap of notes, where nobody says which hand or voice plays what.
    #
    # Each note is asked what tells a tune from what accompanies it, and each step from one note to
    # the next whether one voice would take it. The line that answers best as a whole is the tune.
    # It may wait while others play, which taking the highest note can't.
    #
    # Height, the room above and below, length and the place in the measure told the most about a
    # note in 909 pop songs: https://archives.ismir.net/ismir2022/paper/000091.pdf
    #
    # The steps are how we hear voices, which sing one note at a time, near the last one and in a
    # register of their own: https://doi.org/10.1525/mp.2001.19.1.1
    class LeadVoice
      extend T::Sig

      Answers = T.type_alias { T::Array[Float] }

      # What each answer about a note is worth, and then about a step. They are fitted to what is
      # sung in half of 148 songs with piano, in Corpus::Observations::Tunes.
      WEIGHTS = T.let(
        {
          any: 0.24,
          above: -1.31,
          below: -0.67,
          height: 1.57,
          long: 1.5,
          on_beat: 1.98,
          together: 0.25,
          chord: -0.73,
          comes_back: -1.76,
          goes_on: -0.71,
          octave: 0.45,
          step: 0.68,
          leap: -2.22,
          joined: 0.88,
          cut_off: -0.86,
          away: -3.0
        }.freeze,
        T::Hash[Symbol, Float]
      )
      OF_A_NOTE = 11

      # Ticks on each side of a note that it is compared with.
      NEARBY = T.let(2 * BAR, Integer)

      # Ticks after which an accompaniment comes back to a note.
      BACK = T.let([BEAT, 2 * BEAT, 3 * BEAT, 4 * BEAT].freeze, T::Array[Integer])

      # Ticks by which a singer may be early or late.
      LOOSE = 6

      # How many doublings longer or shorter than its neighbors still count, and other notes at once.
      LONGEST = 2
      FULL = 3

      # The largest step, and how near the notes of an even figure are, in semitones.
      STEP = 2
      FIGURE = 5

      # Notes that make up the register of a voice, and octaves away from it that still count.
      REGISTER = 8
      FURTHEST = 1.5

      # Semitones to a passing note from the one before it, and from there to where the tune goes on.
      # Ticks for which the tune may be silent before one.
      PASSING = 4
      LANDING = 7
      WAITS = T.let(BEAT / 2, Integer)

      # Lines that are followed at once.
      WAYS = 8

      # A line so far, which shares its beginning with others, and the pitch it is around.
      class Way < T::Struct
        const :total, Float
        const :note, T.nilable(Integer)
        const :around, T.nilable(Float)
        const :before, T.nilable(Way)
      end

      # The notes come in order of time. bonus is what else is known about each, such as how loud
      # it was. measures say where the beats are.
      T::Sig::WithoutRuntime.sig {
        params(notes: T::Array[Span], measures: T::Array[Songs::Measure], bonus: T.nilable(T::Array[Float])).void
      }
      def initialize(notes, measures:, bonus: nil)
        @measures = measures
        @notes = notes
        @bonus = T.let(bonus || Array.new(notes.size, 0.0), T::Array[Float])
      end

      # The notes of the tune, one at a time.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Span]) }
      def call = places.map { |index| T.must(@notes[index]) }

      # The same as places in the notes. Singers have few quick notes, and so the line leaves some out
      # that an instrument passes through on its way. They come back here. Another bonus finds another line.
      T::Sig::WithoutRuntime.sig { params(bonus: T::Array[Float]).returns(T::Array[Integer]) }
      def places(bonus: @bonus)
        found = line(bonus:)
        first, last = found.first, found.last
        return [] unless first && last

        between = found.each_cons(2).flat_map { |from, to| [T.must(from), *passing(T.must(from), to:)] }
        [*leading_to(first), *between, last, *passing(last)]
      end

      # The line that answers best, before that.
      T::Sig::WithoutRuntime.sig {
        params(weights: T::Array[Float], bonus: T::Array[Float]).returns(T::Array[Integer])
      }
      def line(weights = WEIGHTS.values, bonus: @bonus)
        of_notes, of_steps = T.must(weights[0...OF_A_NOTE]), T.must(weights[OF_A_NOTE..])
        worth = answers.zip(bonus).map { |one, more| dot(one, of_notes) + T.must(more) }
        ways = T.let([Way.new(total: 0.0)], T::Array[Way])
        moments.each { |struck| ways = onward(ways, struck:, worth:, weights: of_steps) }
        back_from(T.must(ways.max_by(&:total)))
      end

      # The answers of a whole line, added up.
      T::Sig::WithoutRuntime.sig { params(line: T::Array[Integer]).returns(Answers) }
      def sum_of(line)
        around = T.let(nil, T.nilable(Float))
        steps = line.each_cons(2).map { |one, other|
          around = around_after(around, T.must(one))
          step(T.must(one), T.must(other), around:)
        }
        [*added(line.map { |index| T.must(answers[index]) }, OF_A_NOTE), *added(steps, WEIGHTS.size - OF_A_NOTE)]
      end

      private

      # The highest notes between two notes of the tune, or after the last one, where they go on from it
      # in small steps.
      T::Sig::WithoutRuntime.sig { params(from: Integer, to: T.nilable(Integer)).returns(T::Array[Integer]) }
      def passing(from, to: nil)
        last = from
        inside = moments.select { |struck| after?(struck, from) && (to.nil? || after?([to], T.must(struck.first))) }
        inside.filter_map do |struck|
          top = highest(struck)
          last = top if goes_on?(last, top) && (to.nil? || apart(top, to) <= LANDING)
        end
      end

      # The same before the first note.
      T::Sig::WithoutRuntime.sig { params(first: Integer).returns(T::Array[Integer]) }
      def leading_to(first)
        line = [first]
        moments.select { |struck| after?([first], T.must(struck.first)) }.reverse_each do |struck|
          top = highest(struck)
          line.unshift(top) if goes_on?(top, line.first)
        end

        line[0...-1] || []
      end

      T::Sig::WithoutRuntime.sig { params(from: Integer, to: Integer).returns(T::Boolean) }
      def goes_on?(from, to)
        waits = T.must(@notes[to]).first - T.must(@notes[from])[1]
        waits.between?(-LOOSE, WAITS) && apart(from, to).between?(1, PASSING)
      end

      # In semitones.
      T::Sig::WithoutRuntime.sig { params(one: Integer, other: Integer).returns(Integer) }
      def apart(one, other) = (T.must(@notes[one]).last - T.must(@notes[other]).last).abs

      T::Sig::WithoutRuntime.sig { params(struck: T::Array[Integer]).returns(Integer) }
      def highest(struck) = T.must(struck.max_by { |index| T.must(@notes[index]).last })

      T::Sig::WithoutRuntime.sig { params(struck: T::Array[Integer], note: Integer).returns(T::Boolean) }
      def after?(struck, note) = T.must(@notes[T.must(struck.first)]).first > T.must(@notes[note]).first

      T::Sig::WithoutRuntime.sig { params(rows: T::Array[Answers], size: Integer).returns(Answers) }
      def added(rows, size) = rows.empty? ? Array.new(size, 0.0) : rows.transpose.map { |column| column.sum(0.0) }

      # The notes that start together.
      T::Sig::WithoutRuntime.sig { returns(T::Array[T::Array[Integer]]) }
      def moments
        @moments ||= T.let(
          @notes.each_index.chunk_while { |one, other| @notes.dig(one, 0) == @notes.dig(other, 0) }.to_a,
          T.nilable(T::Array[T::Array[Integer]])
        )
      end

      T::Sig::WithoutRuntime.sig do
        params(ways: T::Array[Way], struck: T::Array[Integer], worth: T::Array[Float], weights: T::Array[Float])
          .returns(T::Array[Way])
      end
      def onward(ways, struck:, worth:, weights:)
        longer = struck.map { |note|
          total, before = T.must(ways.map { |way| [way.total + step_worth(way, note, weights:), way] }.max_by(&:first))
          Way.new(total: total + T.must(worth[note]), note:, before:, around: around_after(before.around, note))
        }
        # Ruby leaves ties in another order on macOS than on Linux, so the first of them goes first.
        [*longer, *ways].each_with_index.max_by(WAYS) { |way, at| [way.total, -at] }.map(&:first)
      end

      T::Sig::WithoutRuntime.sig { params(way: Way, note: Integer, weights: T::Array[Float]).returns(Float) }
      def step_worth(way, note, weights:)
        from, around = way.note, way.around
        from && around ? dot(step(from, note, around:), weights) : 0.0
      end

      # A small step, how far a leap is, whether it joins on, whether it cuts the last note off, and
      # how far it is from where the voice has been.
      T::Sig::WithoutRuntime.sig { params(from: Integer, to: Integer, around: Float).returns(Answers) }
      def step(from, to, around:)
        _, stop, before = T.must(@notes[from])
        start, _, pitch = T.must(@notes[to])
        far = (pitch - before).abs
        [
          yes(far.between?(1, STEP)),
          (far - STEP).clamp(0, OCTAVE).fdiv(OCTAVE),
          yes((start - stop).abs <= LOOSE),
          yes(start < stop - LOOSE),
          ((pitch - around).abs / OCTAVE).clamp(0.0, FURTHEST)
        ]
      end

      # Where a voice is after one more note.
      T::Sig::WithoutRuntime.sig { params(around: T.nilable(Float), note: Integer).returns(Float) }
      def around_after(around, note)
        pitch = T.must(@notes[note]).last.to_f
        around ? around + (pitch - around) / REGISTER : pitch
      end

      T::Sig::WithoutRuntime.sig { params(way: Way).returns(T::Array[Integer]) }
      def back_from(way)
        line = T.let([], T::Array[Integer])
        at = T.let(way, T.nilable(Way))
        while at
          line.unshift(T.must(at.note)) if at.note
          at = at.before
        end

        line
      end

      T::Sig::WithoutRuntime.sig { returns(T::Array[Answers]) }
      def answers
        @answers ||= T.let(
          @notes.map { |note| near_of(note).then { |near| [1.0, *place(note, near:), *company(note, near:)] } },
          T.nilable(T::Array[Answers])
        )
      end

      # The room above and below it, its height, its length and whether it is on a beat.
      T::Sig::WithoutRuntime.sig { params(note: Span, near: T::Array[Span]).returns(Answers) }
      def place(note, near:)
        start, stop, pitch = note
        others = near.select { |from, to, other| from <= start && to > start && other != pitch }.map(&:last)
        above, below = others.partition { |other| other > pitch }
        longer = Math.log2([stop - start, 1].max / mean(near.map { |from, to, _| to - from }))
        [
          above.empty? ? 0.0 : room(T.must(above.min) - pitch),
          below.empty? ? 1.0 : room(pitch - T.must(below.max)),
          (pitch - mean(near.map(&:last))) / OCTAVE,
          longer.clamp(-LONGEST, LONGEST).to_f,
          yes(Songs::Measure.at(@measures, tick: start).on_beat?(start))
        ]
      end

      # How many start with it, and end with it too, as in a chord. Then what a figure does: whether it
      # comes back to the note, and goes on as evenly before and after. Last, whether the note is
      # doubled.
      T::Sig::WithoutRuntime.sig { params(note: Span, near: T::Array[Span]).returns(Answers) }
      def company(note, near:)
        start, stop, pitch = note
        together = near.select { |from, _, other| from == start && other != pitch }
        [
          share(together.size, FULL),
          share(together.count { |_, to, _| to == stop }, FULL),
          share(
            BACK.count { |by| near.any? { |from, _, other| other == pitch && (from - start).abs == by } },
            BACK.size
          ),
          share([start - stop, stop - start].count { |by| even?(note, near:, by:) }, 2),
          yes(together.any? { |_, _, other| ((other - pitch) % OCTAVE).zero? })
        ]
      end

      # Whether a note as long as this one comes right before it or after it, and near it.
      T::Sig::WithoutRuntime.sig { params(note: Span, near: T::Array[Span], by: Integer).returns(T::Boolean) }
      def even?(note, near:, by:)
        start, stop, pitch = note
        near.any? { |from, to, other| from == start + by && to == stop + by && (other - pitch).abs <= FIGURE }
      end

      T::Sig::WithoutRuntime.sig { params(note: Span).returns(T::Array[Span]) }
      def near_of(note)
        first = @notes.bsearch_index { |from, _, _| from >= note.first - NEARBY } || 0
        last = @notes.bsearch_index { |from, _, _| from > note.first + NEARBY } || @notes.size
        T.must(@notes[first...last])
      end

      T::Sig::WithoutRuntime.sig { params(answer: T::Boolean).returns(Float) }
      def yes(answer) = answer ? 1.0 : 0.0

      T::Sig::WithoutRuntime.sig { params(count: Integer, most: Integer).returns(Float) }
      def share(count, most) = [count, most].min.fdiv(most)

      T::Sig::WithoutRuntime.sig { params(semitones: Integer).returns(Float) }
      def room(semitones) = share(semitones, OCTAVE)

      T::Sig::WithoutRuntime.sig { params(list: T::Array[Integer]).returns(Float) }
      def mean(list) = [list.sum.fdiv(list.size), 1.0].max

      T::Sig::WithoutRuntime.sig { params(answers: Answers, weights: T::Array[Float]).returns(Float) }
      def dot(answers, weights) = answers.each_with_index.sum(0.0) { |answer, index| answer * T.must(weights[index]) }
    end
  end
end
