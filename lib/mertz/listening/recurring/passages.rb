# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Recurring
      # The notes of a recording, after its measures have vouched for each other and found their rhythm.
      class Passages
        extend T::Sig

        # A note that was heard is at least this sure, and the rest is how clearly it starts.
        HEARD = T.let(Repeats::HEARD, Float)

        # A trace starts at least this strongly.
        LEAST = 0.1

        # What is only a trace stays just below that.
        TRACE = T.let(HEARD - 0.01, Float)

        T::Sig::WithoutRuntime.sig { params(ear: Sections::Ear, grid: Timing::Grid, strikes: Sections::Strikes).void }
        def initialize(ear, grid:, strikes:)
          @ear = ear
          @grid = grid
          @strikes = strikes
          @measures = T.let(
            Songs::Measure.count(grid.meters, finish: grid.finish),
            T::Array[Songs::Measure]
          )
        end

        T::Sig::WithoutRuntime.sig { returns(T::Array[Sections::Struck]) }
        def notes
          found = bars.each_with_index.flat_map { |bar, index|
            start = T.must(@measures[index]).start
            bar.filter_map { |(place, pitch), mark| note_at(start + place, pitch:, mark:) }
          }
          found = found.uniq { |note| [note.at, note.pitch] }.reject { |note|
            in_run?(@grid.time_of(note.at), note.pitch)
          }
          found.sort_by { |note| [note.at, note.pitch] }
        end

        private

        # Measures that come back are all the same, and the others ask those that are most like them.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Repeats::Bar]) }
        def bars
          heard, lengths = marks, @measures.map(&:length)
          repeats = Repeats.new(heard, lengths:)
          hearings = Hearings.new(heard, repeats:, lengths:)
          notes, traces = hearings.together, hearings.together(least: 0.0)
          RhythmBook
            .new(
              repeats.call.each_with_index.map { |bar, index| notes.fetch(index, bar) },
              heard: heard.each_with_index.map { |bar, index| traces.fetch(index, bar) },
              lengths:
            )
            .call
        end

        # What was heard in every measure, and the traces of what may have been missed.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Repeats::Bar]) }
        def marks
          bars = T.let(Array.new(@measures.size) { {} }, T::Array[Repeats::Bar])
          @strikes.notes.each do |note|
            put(bars, tick: @grid.tick_of(note.at), pitch: note.pitch) {
              Repeats::Mark.new(sure: HEARD + (1 - HEARD) * note.onset, note:)
            }
          end

          traces.each { |tick, pitch, sure| put(bars, tick:, pitch:) { Repeats::Mark.new(sure: [sure, TRACE].min) } }
          bars
        end

        # What starts too faintly to be a note by itself, as ticks, pitches and how surely it does. What is
        # next to a note is a part of it.
        T::Sig::WithoutRuntime.sig { returns(T::Array[[Integer, Integer, Float]]) }
        def traces
          known = @strikes.notes.to_set { |note| [note.at.round, note.pitch] }
          Sections::Ear::PITCHES.flat_map do |pitch|
            @ear.starts(pitch, least: LEAST).filter_map { |row|
              step = @grid.step_at(row * Sections::Ear::STEP).round
              next if [step - 1, step, step + 1].any? { |near| known.include?([near, pitch]) }
              next if in_run?(row * Sections::Ear::STEP, pitch)

              [@grid.tick_of(step), pitch, @ear.onset(pitch, row:)]
            }
          end
        end

        # Whether a flourish has the note already.
        T::Sig::WithoutRuntime.sig { params(time: Float, pitch: Integer).returns(T::Boolean) }
        def in_run?(time, pitch)
          @quick ||= T.let(
            @strikes.runs.flatten(1).group_by { |_, high, _| high }.transform_values { |same| same.map(&:first) },
            T.nilable(T::Hash[Integer, T::Array[Float]])
          )
          @quick.fetch(pitch, []).any? { |start| (start - time).abs < Sections::Strikes::AGAIN }
        end

        # Where there is nothing yet.
        T::Sig::WithoutRuntime.sig do
          params(bars: T::Array[Repeats::Bar], tick: Integer, pitch: Integer, blk: T.proc.returns(Repeats::Mark)).void
        end
        def put(bars, tick:, pitch:, &blk)
          index = @measures.bsearch_index { |measure| measure.stop > tick } or return
          place = [tick - T.must(@measures[index]).start, pitch]
          bar = T.must(bars[index])
          bar[place] ||= blk.call
        end

        # Tick => step.
        T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, Integer]) }
        def steps
          @steps ||= T.let(
            @grid.steps_between(-1, @grid.finish).to_h { |step| [@grid.tick_of(step), step] },
            T.nilable(T::Hash[Integer, Integer])
          )
        end

        # A note that was moved, or one that comes back. Nothing goes where the recording has no step, or
        # to a pitch that a guitar doesn't have.
        T::Sig::WithoutRuntime.sig {
          params(tick: Integer, pitch: Integer, mark: Repeats::Mark).returns(T.nilable(Sections::Struck))
        }
        def note_at(tick, pitch:, mark:)
          note = mark.note
          return note if note && @grid.tick_of(note.at) == tick

          step = steps[tick]&.to_f or return note
          return note.with(at: step, stop: [note.stop, step + 1].max) if note
          return unless Sections::Ear::PITCHES.cover?(pitch)

          row = @ear.row_at(@grid.time_of(step))
          stop = @grid.step_at(@ear.fades(pitch, row:) * Sections::Ear::STEP)
          Sections::Struck.new(
            at: step,
            stop: [stop, step + 1].max,
            pitch:,
            onset: mark.sure,
            loudness: @ear.loudness(pitch, row:)
          )
        end
      end
    end
  end
end
