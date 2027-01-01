# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    # Finds the beats in a recording, following the tempo as it drifts. It looks for
    # the pulse that the note starts repeat at, and then for the row of beats that
    # keeps to that pulse while landing on as many note starts as it can (after
    # Daniel Ellis's beat tracker).
    # https://doi.org/10.1080/09298210701653344
    class BeatFinder
      extend T::Sig

      SECONDS_IN_MINUTE = 60.0

      # The tempos to consider, and the one that feels most natural when several fit.
      TEMPOS = T.let(40..200, T::Range[Integer])
      USUAL_TEMPO = 100.0

      # How strongly to prefer the usual tempo. A tempo this many doublings away is
      # worth about 60% as much.
      TEMPO_SPREAD = 1.0

      # How strictly beats keep to the pulse, next to landing on notes.
      STRICTNESS = 100.0

      # The recording is cut into steps this long, in seconds.
      STEP = T.let(Recognizer::HOP.fdiv(Recording::RATE), Float)

      # How much a note says about the beat. Low notes and long ones say more, up to a
      # second long.
      LOW_NOTE = 50
      LOW_NOTE_WEIGHT = 2.0
      SHORT_NOTE_WEIGHT = 0.5
      LONGEST = 1.0

      # A note counts a little in the steps around it, since nobody plays exactly in
      # time. Steps away from the note => how much it counts there.
      BLUR = T.let(
        {-2 => 0.3, -1 => 0.7, 0 => 1.0, 1 => 0.7, 2 => 0.3}.freeze,
        T::Hash[Integer, Float]
      )

      T::Sig::WithoutRuntime.sig { params(notes: T::Array[HeardNote], bpm: T.nilable(Float)).void }
      def initialize(notes, bpm: nil)
        @activity = T.let(normalized(activity_of(notes)), T::Array[Float])
        @bpm = T.let(bpm || likeliest_tempo, Float)
      end

      # Beats a minute.
      T::Sig::WithoutRuntime.sig { returns(Float) }
      attr_reader :bpm

      # When each beat falls, in seconds.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Float]) }
      def beats
        period = SECONDS_IN_MINUTE / bpm / STEP
        totals = T.let([], T::Array[Float])
        previous = T.let([], T::Array[T.nilable(Integer)])
        @activity.each_with_index do |activity, index|
          total, before = best_before(index, totals:, period:)
          totals << activity + total
          previous << before
        end

        follow_back(totals, previous:, period:).map { |index| index * STEP }
      end

      private

      # How much is being struck in each step.
      T::Sig::WithoutRuntime.sig { params(notes: T::Array[HeardNote]).returns(T::Array[Float]) }
      def activity_of(notes)
        steps = (T.must(notes.map(&:stop).max) / STEP).ceil + BLUR.size
        activity = Array.new(steps, 0.0)
        notes.each do |note|
          weight = SHORT_NOTE_WEIGHT + [note.length, LONGEST].min
          weight *= LOW_NOTE_WEIGHT if note.pitch < LOW_NOTE
          BLUR.each do |away, share|
            step = (note.start / STEP).round + away
            activity[step] += weight * share if step >= 0
          end
        end

        activity
      end

      # Moves the average to 0 and the usual distance from it to 1.
      T::Sig::WithoutRuntime.sig { params(activity: T::Array[Float]).returns(T::Array[Float]) }
      def normalized(activity)
        mean = activity.sum / activity.size
        spread = Math.sqrt(activity.sum { |value| (value - mean) ** 2 } / activity.size)
        spread.zero? ? activity : activity.map { |value| (value - mean) / spread }
      end

      T::Sig::WithoutRuntime.sig { returns(Float) }
      def likeliest_tempo
        T.must(TEMPOS.max_by { |tempo| repetition_at(tempo) * naturalness_of(tempo) }).to_f
      end

      # How well the note starts line up with themselves one beat later.
      T::Sig::WithoutRuntime.sig { params(tempo: Integer).returns(Float) }
      def repetition_at(tempo)
        lag = (SECONDS_IN_MINUTE / tempo / STEP).round
        later = @activity.drop(lag)
        together = later.zip(@activity).sum(0.0) { |now, before| now * T.must(before) }
        [together.to_f / @activity.size, 0.0].max
      end

      T::Sig::WithoutRuntime.sig { params(tempo: Integer).returns(Float) }
      def naturalness_of(tempo)
        doublings = Math.log2(tempo / USUAL_TEMPO)
        Math.exp(-(doublings / TEMPO_SPREAD) ** 2 / 2)
      end

      # The best beat to come from, and what the row of beats up to it is worth.
      T::Sig::WithoutRuntime.sig do
        params(index: Integer, totals: T::Array[Float], period: Float)
          .returns([Float, T.nilable(Integer)])
      end
      def best_before(index, totals:, period:)
        earliest, latest = index - (2 * period).round, index - (period / 2).round
        return [0.0, nil] if latest.negative?

        choices = ([earliest, 0].max..latest).map do |before|
          off_pulse = Math.log((index - before) / period)
          [T.must(totals[before]) - STRICTNESS * off_pulse ** 2, before]
        end

        best = T.must(choices.max_by(&:first))
        best.first.positive? ? best : [0.0, nil]
      end

      # Follows the row of beats back from the best one near the end.
      T::Sig::WithoutRuntime.sig do
        params(
          totals: T::Array[Float],
          previous: T::Array[T.nilable(Integer)],
          period: Float
        )
          .returns(T::Array[Integer])
      end
      def follow_back(totals, previous:, period:)
        ending = ([totals.size - period.round, 0].max...totals.size)
        beat = T.let(ending.max_by { |index| T.must(totals[index]) }, T.nilable(Integer))
        beats = T.let([], T::Array[Integer])
        while beat
          beats.unshift(beat)
          beat = previous[beat]
        end

        beats
      end
    end
  end
end
