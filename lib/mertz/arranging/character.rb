# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    # What kind of music it is, so that an arrangement can lean into it: how lively, and how light
    # or dark. The two are independent, as listeners have them.
    # https://doi.org/10.3389/fpsyg.2013.00487
    #
    # Both are fitted to what composers wrote over 325 pieces, such as tranquillo and agitato. In
    # pieces that it hadn't seen, it told lively ones from calm ones 84 times in 100, and light ones
    # from dark ones 80 times.
    class Character
      extend T::Sig

      # A measurement as the average over those pieces, how far they are apart, and what one such
      # distance is worth.
      class Cue < T::Struct
        extend T::Sig

        const :usual, Float
        const :spread, Float
        const :weight, Float

        sig { params(value: Float).returns(Float) }
        def worth(value) = weight * (value - usual) / spread
      end

      # Doublings of the tempo and of the notes a second.
      LIVELY = T.let(
        {
          tempo: Cue.new(usual: 6.531, spread: 0.57, weight: 1.18),
          notes: Cue.new(usual: 2.947, spread: 0.601, weight: 0.65)
        }.freeze,
        T::Hash[Symbol, Cue]
      )

      # The same where nobody wrote a tempo down. One recording can be written at 81 or at 163, so
      # only what sounds counts. That is right 77 times in 100.
      LIVELY_BY_EAR = T.let(
        {notes: Cue.new(usual: 2.947, spread: 0.601, weight: 1.1)}.freeze,
        T::Hash[Symbol, Cue]
      )

      # How much of the home chord's third is major, notes a second, and the share of low notes.
      LIGHT = T.let(
        {
          major: Cue.new(usual: 0.542, spread: 0.339, weight: 1.14),
          notes: Cue.new(usual: 2.947, spread: 0.601, weight: 0.65),
          low: Cue.new(usual: 0.115, spread: 0.069, weight: -0.6)
        }.freeze,
        T::Hash[Symbol, Cue]
      )

      LOW = 48
      MINOR_THIRD = 3
      MAJOR_THIRD = 4

      # How an arrangement leans into each: semitones that the tune wants above the lowest string,
      # the notes of the accompaniment as the ticks between them, with the best first, and how
      # many sound at once.
      class Manner < T::Struct
        const :room, Integer
        const :figures, T::Array[Integer]
        const :most, Integer
      end

      # Calm music has room between its notes, and dark music lies low over its bass.
      MANNERS = T.let(
        {
          bright: Manner.new(room: 18, figures: [EIGHTH, BEAT], most: 2),
          mellow: Manner.new(room: 15, figures: [BEAT, EIGHTH, 2 * BEAT], most: 2),
          somber: Manner.new(room: 12, figures: [BEAT, 2 * BEAT], most: 2),
          stormy: Manner.new(room: 14, figures: [EIGHTH, BEAT], most: 3)
        }.freeze,
        T::Hash[Symbol, Manner]
      )

      # Measures that make up a climax, and the least that come before it.
      CLIMAX = 4
      BEFORE = 4

      # written says whether somebody wrote the song down, tempo and all.
      sig { params(song: Midi::Song, written: T::Boolean).void }
      def initialize(song, written: true)
        @song = song
        @written = written
        @notes = T.let(song.notes.map { |start, stop, pitch| [start.to_i, stop.to_i, pitch] }.sort, T::Array[Span])
        @clock = T.let(Clock.new(song.tempos.map { |tick, bpm| [tick.to_i, bpm] }), Clock)
      end

      # A tab may come from a recording, where nobody wrote a tempo down, so only what sounds counts.
      sig { params(tab: Tab).returns(Character) }
      def self.of(tab)
        spans = tab.steps.flat_map { |step| step.ends.map { |pitch, stop| [step.tick, stop, pitch] } }
        song = Midi::Song.new(
          tracks: [spans],
          tempos: tab.clock.tempos.map { |tick, bpm| [tick.to_f, bpm] },
          meters: tab.measures.map { |measure| [measure.start, *measure.meter] },
          keys: [[0.0, tab.key]]
        )
        new(song, written: false)
      end

      # From below 0, calm, to above it.
      sig { returns(Float) }
      def lively = worth(@written ? LIVELY : LIVELY_BY_EAR)

      # From below 0, dark, to above it.
      sig { returns(Float) }
      def light = worth(LIGHT)

      # What was measured, by the names of the cues.
      sig { returns(T::Hash[Symbol, Float]) }
      def measured
        @measured ||= T.let(
          {
            tempo: tempo,
            notes: density,
            major: major,
            low: @notes.count { |_, _, pitch| pitch < LOW }.fdiv(@notes.size)
          },
          T.nilable(T::Hash[Symbol, Float])
        )
      end

      sig { returns(Symbol) }
      def name
        return lively.positive? ? :bright : :mellow if light.positive?

        lively.positive? ? :stormy : :somber
      end

      sig { returns(Manner) }
      def manner = T.must(MANNERS[name])

      # The ticks of the few measures that everything leads to: the loudest, highest and fullest.
      sig { returns(T::Range[Integer]) }
      def climax
        measures = Measure.count(@song.meters, finish: @notes.map { |_, stop, _| stop }.max || 0)
        return (0...0) if measures.size < BEFORE + 2 * CLIMAX

        weights = weights_of(measures)
        first = T.must((BEFORE..measures.size - CLIMAX).max_by { |index| T.must(weights[index, CLIMAX]).sum(0.0) })
        (T.must(measures[first]).start...T.must(measures[first + CLIMAX - 1]).stop)
      end

      private

      sig { params(cues: T::Hash[Symbol, Cue]).returns(Float) }
      def worth(cues) = cues.sum(0.0) { |name, cue| cue.worth(measured.fetch(name)) }

      # In doublings, the one in the middle.
      sig { returns(Float) }
      def tempo
        speeds = @song.tempos.map(&:last).sort
        Math.log2(T.must(speeds[speeds.size / 2]))
      end

      sig { returns(Float) }
      def density
        seconds = @clock.seconds_at(@notes.map { |_, stop, _| stop }.max || 0)
        Math.log2([@notes.size / [seconds, 1.0].max, 0.05].max)
      end

      # From 0, where the third of the home chord is always minor, to 1.
      sig { returns(Float) }
      def major
        lengths = Array.new(OCTAVE, 0.0)
        @notes.each { |start, stop, pitch| lengths[pitch % OCTAVE] += stop - start }
        minor = lengths.fetch((@song.home + MINOR_THIRD) % OCTAVE)
        major = lengths.fetch((@song.home + MAJOR_THIRD) % OCTAVE)
        total = minor + major
        total.zero? ? T.must(LIGHT[:major]).usual : major / total
      end

      sig { params(measures: T::Array[Measure]).returns(T::Array[Float]) }
      def weights_of(measures)
        inside = measures.map { |measure| @notes.select { |start, _, _| measure.include?(start) } }
        loud = measures.map { |measure| loudness_at(measure.start) }
        full = inside.map { |notes| notes.size.to_f }
        high = inside.map { |notes| (notes.map(&:last).max || LOW).to_f }
        [loud, full, high].map { |list| Statistics.standard(list) }.transpose.map { |one| one.sum(0.0) }
      end

      sig { params(tick: Integer).returns(Float) }
      def loudness_at(tick)
        name = @song.dynamics_of.take_while { |at, _| at <= tick }.last&.last
        (Dynamics::USUAL.keys.index(name) || Dynamics::USUAL.size / 2).to_f
      end

    end
  end
end
