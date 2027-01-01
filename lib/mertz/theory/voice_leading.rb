# typed: strict
# frozen_string_literal: true

module Mertz
  module Theory
    # Measures how far the voices travel between two sets of notes.
    module VoiceLeading
      extend T::Sig

      class Move < T::Struct
        extend T::Sig

        const :from, Integer
        const :to, Integer

        T::Sig::WithoutRuntime.sig { returns(Integer) }
        def semitones = to - from

        T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
        def held? = from == to
      end

      # A repeated perfect fifth or octave between the outer voices.
      class Parallel < T::Struct
        const :bar, String
        const :interval, String
        const :from, String
        const :to, String
      end

      PERFECT = T.let(
        [Interval[:unison].semitones, Interval[:perfect_fifth].semitones].freeze,
        T::Array[Integer]
      )

      module_function

      # Pairs up voices so the total movement is smallest. Minimal voice leadings
      # need no crossings, so a walk through the table of sorted notes finds one even
      # when the chords have different numbers of notes (after Tymoczko).
      # https://doi.org/10.1126/science.1126287
      T::Sig::WithoutRuntime.sig { params(from: T::Array[Integer], to: T::Array[Integer]).returns(T::Array[Move]) }
      def moves(from:, to:)
        from, to = from.sort, to.sort
        best = T.let({}, T::Hash[[Integer, Integer], [Integer, T::Array[Move]]])
        from.each_with_index do |start, row|
          to.each_with_index do |finish, column|
            before = [[row - 1, column - 1], [row - 1, column], [row, column - 1]]
            routes = before.filter_map { |cell| best[cell] }
            distance, path = routes.min_by(&:first) || [0, []]
            move = Move.new(from: start, to: finish)
            best[[row, column]] = [distance + (start - finish).abs, path + [move]]
          end
        end

        best.fetch([from.size - 1, to.size - 1]).last
      end

      T::Sig::WithoutRuntime.sig { params(from: T::Array[Integer], to: T::Array[Integer]).returns(Integer) }
      def distance(from:, to:) = moves(from:, to:).sum { |move| move.semitones.abs }

      # Whether the outer voices move the same way from one fifth or octave to another.
      T::Sig::WithoutRuntime.sig { params(from: T::Array[Integer], to: T::Array[Integer]).returns(T::Boolean) }
      def parallel?(from:, to:)
        return false if from.size < 2 || to.size < 2

        low, high = T.must(from.min), T.must(from.max)
        next_low, next_high = T.must(to.min), T.must(to.max)
        interval = (high - low) % OCTAVE
        return false unless PERFECT.include?(interval) && (next_high - next_low) % OCTAVE == interval

        bass, melody = next_low - low, next_high - high
        (bass.positive? && melody.positive?) || (bass.negative? && melody.negative?)
      end

      # Outer-voice parallels in a score, checked wherever melody and bass both move.
      T::Sig::WithoutRuntime.sig { params(score: Scores::Score).returns(T::Array[Parallel]) }
      def parallels(score)
        moments = (score.melody.map(&:onset) & score.bass.map(&:onset)).map { |time| score.at(time) }
        Common::Neighbors.in(moments).filter_map do |before, after|
          from, to = before.map(&:midi), after.map(&:midi)
          next unless parallel?(from:, to:)

          Parallel.new(
            bar: T.must(after.max_by(&:onset)).bar.number,
            interval: octaves?(to) ? "octaves" : "fifths",
            from: outer_names(before),
            to: outer_names(after)
          )
        end
      end

      # Whether the outer notes have the same name.
      T::Sig::WithoutRuntime.sig { params(midis: T::Array[Integer]).returns(T::Boolean) }
      def octaves?(midis) = ((T.must(midis.max) - T.must(midis.min)) % OCTAVE).zero?

      T::Sig::WithoutRuntime.sig { params(notes: T::Array[Scores::Note]).returns(String) }
      def outer_names(notes) = notes.minmax_by(&:midi).map { |note| note.pitch.to_s }.join(" ")
    end
  end
end
