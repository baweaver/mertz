# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Timing
      # Tells the meter of a section. Each meter that it could be is laid over it, barlines and all, and
      # asked how much the first beats stand out, how much the others do, and whether every measure
      # stands out where the one before it does.
      #
      # What stands out is a bass, many notes, another chord, or a long note. The last is a rule of how
      # we hear meter, number 5 of Lerdahl and Jackendoff's: a strong beat is where a long note starts.
      # https://en.wikipedia.org/wiki/Generative_theory_of_tonal_music
      #
      # Music also comes back after whole measures. How much a piece is like itself so many beats later told
      # Shibata, Nakamura and Yoshii the meter of 97.5 songs in 100, where a model of rhythm knew 87.7.
      # https://arxiv.org/abs/2008.12710
      class MeterJudge
        extend T::Sig

        # Accents as lists that go step by step: bass, many notes, change of chord, length.
        Accents = T.type_alias { T::Array[T::Array[Float]] }

        # A step may be a sixteenth or an eighth, which the ticks say. In 12/8 a beat of 4/4 has three.
        CANDIDATES = T.let(
          [
            Meter.new(steps: 8, ticks: 24, beats: 4, unit: 4),
            Meter.new(steps: 16, ticks: 12, beats: 4, unit: 4),
            Meter.new(steps: 6, ticks: 24, beats: 3, unit: 4),
            Meter.new(steps: 12, ticks: 12, beats: 3, unit: 4),
            Meter.new(steps: 6, ticks: 24, beats: 6, unit: 8),
            Meter.new(steps: 12, ticks: 12, beats: 6, unit: 8),
            Meter.new(steps: 12, ticks: 24, beats: 12, unit: 8)
          ].freeze,
          T::Array[Meter]
        )

        # What each answer is worth: for each kind of accent the first beat, the others, and likeness.
        # Then slips, how far a beat and a measure are from their usual lengths, and what the meters
        # are worth by themselves, and how much the music comes back after whole measures. Fitted to written pieces, in Corpus::Observations::Meters.
        WEIGHTS = T.let(
          [
            0.683,
            0.37,
            0.418,
            0.57,
            0.534,
            0.321,
            0.673,
            0.542,
            0.283,
            0.949,
            0.649,
            0.301,
            -0.014,
            -0.022,
            -0.53,
            0.311,
            -0.08,
            -0.622,
            1.644
          ].freeze,
          T::Array[Float]
        )

        # Steps shorter than this many seconds are sixteenths, and others eighths.
        SIXTEENTH = 0.185

        # Seconds in a usual beat and a usual measure.
        BEAT = 0.55
        MEASURE = 2.0

        # So many measures later the music is compared with itself.
        LATER = T.let((1..4), T::Range[Integer])

        # Those that are worth something by themselves. 12/8 is what they are compared with.
        NAMES = T.let(%w[4/4 3/4 6/8].freeze, T::Array[String])

        # length is that of a step, in seconds, and likeness how much the section is like itself after each
        # number of steps.
        T::Sig::WithoutRuntime.sig { params(accents: Accents, length: Float, likeness: T::Array[Float]).void }
        def initialize(accents, length:, likeness:)
          @likeness = likeness
          @accents = accents
          @length = length
          @sum = T.let(accents.transpose.map { |step| step.sum(0.0) }, T::Array[Float])
        end

        # Whether it is in two or in three is one question, and how to write it down another.
        T::Sig::WithoutRuntime.sig { returns(Meter) }
        def call
          same = CANDIDATES.zip(answers).group_by { |meter, _| meter.to_s }
          best = same.values.max_by { |pairs|
            pairs.sum(0.0) { |_, list| Math.exp(MeterJudge.worth(T.must(list), weights: WEIGHTS)) }
          }
          written = T.must(best).map(&:first)
          short = @length < SIXTEENTH
          T.must(written.find { |meter| (meter.ticks == EIGHTH) != short } || written.first)
        end

        # For each of the candidates.
        T::Sig::WithoutRuntime.sig { returns(T::Array[T::Array[Float]]) }
        def answers = CANDIDATES.map { |meter| answers_of(meter) }

        T::Sig::WithoutRuntime.sig { params(answers: T::Array[Float], weights: T::Array[Float]).returns(Float) }
        def self.worth(answers, weights:) = answers.zip(weights).sum(0.0) { |answer, weight| answer * weight.to_f }

        private

        T::Sig::WithoutRuntime.sig { params(meter: Meter).returns(T::Array[Float]) }
        def answers_of(meter)
          starts = Barlines.new(@sum, meter:).starts
          [
            *@accents.flat_map { |accents| standing_out(accents, meter:, starts:) },
            starts.each_cons(2).count { |one, other| T.must(other) - T.must(one) != meter.steps }.fdiv(starts.size),
            Math.log2(meter.beat * @length / BEAT) ** 2,
            Math.log2(meter.steps * @length / MEASURE) ** 2,
            *NAMES.map { |name| name == meter.to_s ? 1.0 : 0.0 },
            average(LATER.filter_map { |measures| @likeness[measures * meter.steps] })
          ]
        end

        T::Sig::WithoutRuntime.sig do
          params(accents: T::Array[Float], meter: Meter, starts: T::Array[Integer]).returns(T::Array[Float])
        end
        def standing_out(accents, meter:, starts:)
          others = (meter.beat...meter.steps).step(meter.beat)
          alike = starts.each_cons(2).map { |one, other|
            (0...meter.steps).sum(0.0) { |step| at(accents, T.must(one) + step) * at(accents, T.must(other) + step) } /
              meter.steps
          }
          [
            average(starts.map { |start| at(accents, start) }),
            average(starts.flat_map { |start| others.filter_map { |beat| accents[start + beat] } }),
            average(alike)
          ]
        end

        T::Sig::WithoutRuntime.sig { params(accents: T::Array[Float], step: Integer).returns(Float) }
        def at(accents, step) = accents[step] || 0.0

        T::Sig::WithoutRuntime.sig { params(list: T::Array[Float]).returns(Float) }
        def average(list) = list.sum(0.0) / [list.size, 1].max
      end
    end
  end
end
