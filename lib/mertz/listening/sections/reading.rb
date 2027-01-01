# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Sections
      # A recording read section by section, each at its own speed and in its own meter, with
      # its quiet notes, its flourishes and its tune.
      class Reading
        extend T::Sig

        # The most notes to pass on at once besides the tune, unless all of them are certain. The lowest is always one.
        MOST = 4

        # In ticks: how close the notes of a flourish may be, and the grid their goal is on.
        CLOSEST = 6
        FURTHEST = 12
        SIXTEENTH = T.let(BEAT / 4, Integer)

        # A note that lasts less can't be written.
        SHORTEST = 6

        # Semitones below the tune.
        FAR = 12

        # In ticks: how early or late a note of the tune may end and still lead into the next.
        LOOSE = T.let(EIGHTH, Integer)

        # A note that isn't in a flourish sounds for at least this long.
        USUAL = 12

        T::Sig::WithoutRuntime.sig do
          params(recording: Recording, beside: T.nilable(Recording), recognizer: Recognizer).returns(Reading)
        end
        def self.of(recording, beside: nil, recognizer: Recognizer.new)
          other = Ear.new(recognizer.frames(beside)) if beside
          new(recognizer.frames(recording), loudness: Loudness.of(recording), beside: other)
        end

        # Without loudness there are no dynamics. certain says that every note was heard as it was played, and
        # needs no other measure to vouch for it. beside is another recording of the same song,
        # which can confirm what is only played once.
        T::Sig::WithoutRuntime.sig {
          params(frames: T::Array[Frame], loudness: T.nilable(Loudness), beside: T.nilable(Ear), certain: T::Boolean)
            .void
        }
        def initialize(frames, loudness: nil, beside: nil, certain: false)
          @certain = certain
          @loudness = loudness
          @ear = T.let(Ear.new(frames), Ear)
          pulse = Timing::Pulse.new(@ear)
          raise Error, "No steady pulse heard" if pulse.sections.empty?

          @parts = T.let(Timing::Meters.new(@ear, pulse:).parts, T::Array[Timing::Part])
          @grid = T.let(Timing::Grid.new(pulse.times, parts:), Timing::Grid)
          @strikes = T.let(Strikes.new(@ear, grid:, beside:, certain:), Strikes)
        end

        # Whether every note was heard as it was played.
        T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
        def certain? = @certain

        T::Sig::WithoutRuntime.sig { returns(Ear) }
        attr_reader :ear

        T::Sig::WithoutRuntime.sig { returns(T::Array[Timing::Part]) }
        attr_reader :parts

        T::Sig::WithoutRuntime.sig { returns(Timing::Grid) }
        attr_reader :grid

        # After the measures that are alike have vouched for each other.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Struck]) }
        def notes
          @notes ||= T.let(
            @certain ? @strikes.notes : Recurring::Passages.new(@ear, grid: @grid, strikes: @strikes).notes,
            T.nilable(T::Array[Struck])
          )
        end

        T::Sig::WithoutRuntime.sig { returns(Theory::Key) }
        def key
          weights = Array.new(OCTAVE, 0.0)
          notes.each { |note| weights[note.pitch % OCTAVE] += note.loudness * [note.stop - note.at, 8].min }
          Theory::Key.from_weights(weights)
        end

        # The tune is the first track, and everything else the second.
        T::Sig::WithoutRuntime.sig { returns(Songs::Midi::Song) }
        def song
          @song ||= T.let(
            Melody.in(notes, grid:, second: (@strikes.second if @certain)).then { |tune|
              Songs::Midi::Song.new(
                tracks: [tune_spans(tune), other_spans(tune)],
                tempos: grid.tempos,
                meters: grid.meters,
                dynamics: [dynamics],
                keys: [[0.0, key.signature]]
              )
            },
            T.nilable(Songs::Midi::Song)
          )
        end

        T::Sig::WithoutRuntime.sig { returns(String) }
        def to_s = "#{parts.map(&:to_s).slice_when { |one, other| one != other }.map(&:first).join(", then ")}, #{key}"

        private

        T::Sig::WithoutRuntime.sig { returns(T::Array[Songs::Dynamics::Change]) }
        def dynamics
          measures = Songs::Measure.count(grid.meters, finish: grid.finish)
          @loudness&.dynamics(measures, grid:) || []
        end

        # The tune waits while a flourish goes by.
        T::Sig::WithoutRuntime.sig { params(tune: T::Array[Struck]).returns(T::Array[Span]) }
        def tune_spans(tune)
          quick = high_runs(tune).flat_map { |run| spans_of(run) }
          sung = joined(tune.map { |note| span(note) }).reject { |start, _, _|
            quick.any? { |other, _, _| (other - start).abs < CLOSEST }
          }
          [*sung, *quick].sort
        end

        # The flourishes that lead to the tune. One that lands far below it is accompaniment.
        T::Sig::WithoutRuntime.sig { params(tune: T::Array[Struck]).returns(T::Array[Run]) }
        def high_runs(tune)
          @strikes.runs.select do |run|
            time, goal, = run.fetch(-1)
            near = tune.min_by { |note| (grid.time_of(note.at) - time).abs }
            near.nil? || near.pitch - goal < FAR
          end
        end

        # Nobody lets go of a note at the same moment twice. A note of the tune that nearly
        # reaches the next one was meant to.
        T::Sig::WithoutRuntime.sig { params(spans: T::Array[Span]).returns(T::Array[Span]) }
        def joined(spans)
          spans.zip(spans.drop(1)).map do |(start, stop, pitch), following|
            coming = following&.first
            near = coming && coming > start && (coming - stop).between?(-LOOSE, LOOSE)
            [start, near ? coming : stop, pitch]
          end
        end

        T::Sig::WithoutRuntime.sig { params(tune: T::Array[Struck]).returns(T::Array[Span]) }
        def other_spans(tune)
          moments = (notes - tune).group_by(&:at).values
          kept = @certain ? moments.flatten(1) : moments.flat_map { |together| surest(together) }
          low = (@strikes.runs - high_runs(tune)).flat_map { |run| spans_of(run) }
          [*kept.map { |note| span(note) }, *low].sort
        end

        T::Sig::WithoutRuntime.sig { params(together: T::Array[Struck]).returns(T::Array[Struck]) }
        def surest(together)
          low = T.must(together.min_by(&:pitch))
          [low, *(together - [low]).max_by(MOST - 1) { |note| note.onset + note.loudness }]
        end

        T::Sig::WithoutRuntime.sig { params(note: Struck).returns(Span) }
        def span(note)
          start = grid.tick_of(note.at)
          stop = [grid.tick_of(note.stop).fdiv(SIXTEENTH).round * SIXTEENTH, start + USUAL].max
          [start, stop.clamp(start + SHORTEST, [grid.finish, start + SHORTEST].max), note.pitch]
        end

        # In rhythm: the goal of a flourish comes on a step, and the others are evenly spaced before
        # it.
        T::Sig::WithoutRuntime.sig { params(run: Run).returns(T::Array[Span]) }
        def spans_of(run)
          goal = grid.tick_of(grid.step_at(run.fetch(-1).first).round)
          gap = gap_of(run)
          run.each_with_index.filter_map do |(_, pitch, row), index|
            start = goal - gap * (run.size - 1 - index)
            next if start.negative?

            faded = grid.tick_of(grid.step_at(ear.fades(pitch, row:) * Ear::STEP))
            [start, [start + gap, faded].max, pitch]
          end
        end

        # Ticks from one of its notes to the next.
        T::Sig::WithoutRuntime.sig { params(run: Run).returns(Integer) }
        def gap_of(run)
          first, last = [run.first, run.last].map { |note| grid.step_at(T.must(note).first) }
          ticks = grid.tick_of(T.must(last)) - grid.tick_of(T.must(first))
          ticks.fdiv(run.size - 1) > (CLOSEST + FURTHEST) / 2.0 ? FURTHEST : CLOSEST
        end
      end
    end
  end
end
