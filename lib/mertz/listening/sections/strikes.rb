# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Sections
      # A note on the steps of the pulse. at and stop may lie between two steps.
      class Struck < T::Struct
        const :at, Float
        const :stop, Float
        const :pitch, Integer
        const :onset, Float
        const :loudness, Float
      end

      # Quick notes that go one way to a goal, as [seconds, pitch, frame].
      Run = T.type_alias { T::Array[[Float, Integer, Integer]] }

      # Finds the notes of a recording and where on the pulse they belong.
      class Strikes
        extend T::Sig

        # As a share of a step: how far from one a note may be, and how clear a note has to be
        # to stay between two.
        NEAR = 0.36
        BETWEEN = 0.45

        # Semitones from a note up to its overtones, and how much weaker those are.
        OVERTONES = T.let([*NoteFinder::OVERTONES, 36].freeze, T::Array[Integer])
        WEAKER = 0.85

        # An overtone never starts this strongly. A note that does was played, such as the top of
        # an octave.
        PLAYED = 0.6

        # A note a semitone next to a louder one is its shadow unless it starts this strongly. Of
        # those, one in four was in a second recording, and of all others nearly two in three.
        SHADOW = 0.5

        # A note that comes again this soon while it sounds is one note on a guitar. Seconds.
        AGAIN = 0.42

        # The same where every note is certain, and a repeated one was struck again.
        CERTAINLY_AGAIN = 0.1

        # It sounds until then if it stops less than this share of a step before. In a turn, the
        # note between has stopped it.
        STILL = 0.4

        # A run of quick notes has at least so many, this far apart in seconds and semitones, and
        # each of them is this clear. They follow each other faster than this share of a step.
        FEWEST = 3
        FAST = T.let((0.03..0.15), T::Range[Float])
        REACH = T.let((1..7), T::Range[Integer])
        CLEAR_IN_RUN = 0.28
        FASTER = 0.75

        # How strongly they start on average, and the last of them.
        MEANT = 0.45
        LANDS = 0.5

        # How often a flourish is played, at least.
        COMES_BACK = 3

        # A note is a stray if its name is nowhere in so many steps around it, nor a measure
        # before or after. One in five of those was in a second recording, and of all others three
        # in five. A loud one may stay.
        COMPANY = 6
        LOUD_STRAY = 0.6

        # What a semitone is worth in seconds when choosing the next note of a run.
        SEMITONE = 0.02

        # Seconds in which two starts are the same one, and those near a run.
        TOGETHER = 0.05
        NEAR_RUN = 0.12

        # beside hears another recording of the same song. certain says that every note was played, so that none is left
        # out.
        T::Sig::WithoutRuntime.sig {
          params(ear: Ear, grid: Timing::Grid, beside: T.nilable(Ear), certain: T::Boolean).void
        }
        def initialize(ear, grid:, beside: nil, certain: false)
          @ear = ear
          @grid = grid
          @beside = beside
          @certain = certain
          @again = T.let(certain ? CERTAINLY_AGAIN : AGAIN, Float)
        end

        # The notes on the steps, without those in runs and without quick repeats.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Struck]) }
        def notes
          @notes ||= T.let(
            without_strays(
              without_runs(without_shadows(without_overtones(found)))
                .group_by(&:pitch)
                .values
                .flat_map { |same| held(same) }
            )
              .sort_by { |note| [note.at, note.pitch] },
            T.nilable(T::Array[Struck])
          )
        end

        # The flourishes, whose notes each keep a moment of their own. Of 1,743 quick runs in
        # thirteen songs, a third were in a second recording too, and neither loudness nor
        # evenness told which. Those that came back were as real as any note, so a flourish has to
        # come back, as a motif does, or be in the second recording.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Run]) }
        def runs
          @runs ||= T.let(
            separate_runs.then { |runs|
              times = runs.map { |run| names_of(run) }.tally
              runs.select { |run| times.fetch(names_of(run)) >= COMES_BACK || confirmed?(run) }
            },
            T.nilable(T::Array[Run])
          )
        end

        # The other recording, if it is of the same music.
        T::Sig::WithoutRuntime.sig { returns(T.nilable(Checking::Second)) }
        def second
          other = @beside or return

          @second ||= T.let(
            Checking::Second.new(other, starts: found.map { |note| [@grid.time_of(note.at), note.pitch] }),
            T.nilable(Checking::Second)
          )
          @second if @second.sure?
        end

        private

        T::Sig::WithoutRuntime.sig { returns(T::Array[Struck]) }
        def found
          Ear::PITCHES.flat_map do |pitch|
            places = @ear.starts(pitch).filter_map { |row|
              at = place_of(row, pitch:)
              [at, row] if at
            }
            strongest = places.group_by(&:first).map { |at, same|
              [at, T.must(same.map(&:last).max_by { |row| @ear.onset(pitch, row:) })]
            }
            rows = strongest.sort
            rows.zip(rows.drop(1)).map { |(at, row), following| struck(pitch, at:, row:, before: following&.last) }
          end
        end

        T::Sig::WithoutRuntime.sig do
          params(pitch: Integer, at: Float, row: Integer, before: T.nilable(Integer)).returns(Struck)
        end
        def struck(pitch, at:, row:, before:)
          faded = @ear.fades(pitch, row:, before:)
          faded = before if before && before - faded < Ear::PATIENCE
          Struck.new(
            at:,
            stop: @grid.step_at(faded * Ear::STEP),
            pitch:,
            onset: @ear.onset(pitch, row:),
            loudness: @ear.loudness(pitch, row:)
          )
        end

        # The step it was meant for, or halfway between two if it is clearly there.
        T::Sig::WithoutRuntime.sig { params(row: Integer, pitch: Integer).returns(T.nilable(Float)) }
        def place_of(row, pitch:)
          return certain_place(row, pitch:) if @certain

          step = @grid.step_at(row * Ear::STEP)
          before = step.floor
          part = step - before
          return before.to_f if part < NEAR
          return before + 1.0 if part > 1 - NEAR

          clear = @ear.onset(pitch, row:) >= BETWEEN && @grid.length_at(step) > Timing::MeterJudge::SIXTEENTH
          before + 0.5 if clear
        end

        # Nothing that was played is left out, and what is quicker than the pulse goes where it was meant to.
        T::Sig::WithoutRuntime.sig { params(row: Integer, pitch: Integer).returns(Float) }
        def certain_place(row, pitch:)
          @ornaments ||= T.let(
            Ornaments.new(
              Ear::PITCHES.flat_map { |one| @ear.starts(one).map { |at| [at * Ear::STEP, one] } },
              grid: @grid
            ),
            T.nilable(Ornaments)
          )
          time = row * Ear::STEP
          @ornaments.places.fetch([time, pitch]) { @grid.step_at(time).round.to_f }
        end

        T::Sig::WithoutRuntime.sig { params(notes: T::Array[Struck]).returns(T::Array[Struck]) }
        def without_overtones(notes)
          together = notes.group_by(&:at)
          notes.reject do |note|
            together.fetch(note.at).any? { |low|
              OVERTONES.include?(note.pitch - low.pitch) &&
                note.loudness < WEAKER *
                low.loudness &&
                note.onset < [low.onset, PLAYED].min
            }
          end
        end

        T::Sig::WithoutRuntime.sig { params(notes: T::Array[Struck]).returns(T::Array[Struck]) }
        def without_shadows(notes)
          together = notes.group_by(&:at)
          notes.reject do |note|
            note.onset < SHADOW &&
              together.fetch(note.at).any? { |other|
                (other.pitch - note.pitch).abs == 1 && other.loudness > note.loudness
              }
          end
        end

        T::Sig::WithoutRuntime.sig { params(notes: T::Array[Struck]).returns(T::Array[Struck]) }
        def without_strays(notes)
          places = notes.group_by { |note| note.pitch % OCTAVE }.transform_values { |same| same.map(&:at).sort }
          notes.select do |note|
            note.loudness >= LOUD_STRAY || company?(note, places: places.fetch(note.pitch % OCTAVE))
          end
        end

        # Whether the same name is played nearby. places are where it is played, in order.
        T::Sig::WithoutRuntime.sig { params(note: Struck, places: T::Array[Float]).returns(T::Boolean) }
        def company?(note, places:)
          measure = @grid.measure_at(note.at)
          first = places.bsearch_index { |at| at >= note.at - [COMPANY, measure].max } || 0
          near = T.must(places[first..]).take_while { |at| at <= note.at + [COMPANY, measure].max }
          near.count { |at| (at - note.at).abs <= COMPANY || (at - note.at).abs == measure } > 1
        end

        # The same pitch: quick repeats become one note, and a longer row of them keeps its beat.
        T::Sig::WithoutRuntime.sig { params(same: T::Array[Struck]).returns(T::Array[Struck]) }
        def held(same)
          rows = same.sort_by(&:at).slice_when { |one, other|
            other.at - one.stop > STILL || apart(one, other) > @again
          }
          rows.flat_map do |row|
            kept = spaced(row)
            last = row.map(&:stop).max
            kept.zip(kept.drop(1)).map { |note, following| note.with(stop: following&.at || last) }
          end
        end

        # Those that don't come too soon after the one before.
        T::Sig::WithoutRuntime.sig { params(row: T::Array[Struck]).returns(T::Array[Struck]) }
        def spaced(row)
          row.each_with_object(T.let([], T::Array[Struck])) do |note, kept|
            before = kept.last
            kept << note if before.nil? || apart(before, note) > @again
          end
        end

        T::Sig::WithoutRuntime.sig { params(one: Struck, other: Struck).returns(Float) }
        def apart(one, other) = @grid.time_of(other.at) - @grid.time_of(one.at)

        T::Sig::WithoutRuntime.sig { params(run: Run).returns(T::Boolean) }
        def confirmed?(run)
          !@certain && (second&.run?(run) || false)
        end

        # The longest win where two overlap.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Run]) }
        def separate_runs
          kept = T.let([], T::Array[Run])
          possible_runs.sort_by { |run| -run.size }.each do |run|
            kept << run if kept.none? { |other| overlap?(run, other) }
          end

          kept.sort_by { |run| run.fetch(0).first }
        end

        T::Sig::WithoutRuntime.sig { params(run: Run).returns(T::Array[Integer]) }
        def names_of(run) = run.map { |_, pitch, _| pitch % OCTAVE }

        T::Sig::WithoutRuntime.sig { returns(T::Array[Run]) }
        def possible_runs
          heard = clear_starts
          runs = heard.each_index.flat_map { |index| [1, -1].map { |way| run_from(heard, index:, way:) } }
          runs.select { |run| run.size >= FEWEST && fast?(run) && meant?(run) }
        end

        # What starts clearly, in order.
        T::Sig::WithoutRuntime.sig { returns(Run) }
        def clear_starts
          all = Ear::PITCHES
            .flat_map { |pitch|
              @ear.starts(pitch, least: CLEAR_IN_RUN).map { |row| [row * Ear::STEP, pitch, row] }
            }
            .sort
          all.reject do |time, pitch, row|
            loud = @ear.loudness(pitch, row:)
            all.any? { |other, low, at|
              (other - time).abs < TOGETHER &&
                OVERTONES.include?(pitch - low) &&
                loud < WEAKER *
                @ear.loudness(low, row: at)
            }
          end
        end

        # As far as notes go on in one direction, up for 1 and down for -1.
        T::Sig::WithoutRuntime.sig { params(heard: Run, index: Integer, way: Integer).returns(Run) }
        def run_from(heard, index:, way:)
          run = heard[index, 1] || []
          loop do
            time, pitch, = run.fetch(-1)
            near = T.must(heard[index + 1..]).take_while { |start, _, _| start <= time + FAST.end }
            near = near.select { |start, other, _| start >= time + FAST.begin && REACH.cover?((other - pitch) * way) }
            following = near.min_by { |start, other, _| start - time + SEMITONE * (other - pitch).abs }
            break run unless following

            run << following
          end
        end

        # A flourish is struck on purpose and lands on something. Faint notes in a row are a chord
        # that was rolled, or its echo.
        T::Sig::WithoutRuntime.sig { params(run: Run).returns(T::Boolean) }
        def meant?(run)
          onsets = run.map { |_, pitch, row| @ear.onset(pitch, row:) }
          onsets.sum(0.0) / onsets.size >= MEANT && onsets.fetch(-1) >= LANDS
        end

        T::Sig::WithoutRuntime.sig { params(run: Run).returns(T::Boolean) }
        def fast?(run)
          first, last = T.must(run.first).first, T.must(run.last).first
          (last - first) / (run.size - 1) < FASTER * @grid.length_at(@grid.step_at(first))
        end

        T::Sig::WithoutRuntime.sig { params(one: Run, other: Run).returns(T::Boolean) }
        def overlap?(one, other)
          T.must(other.first).first <= T.must(one.last).first && T.must(one.first).first <= T.must(other.last).first
        end

        T::Sig::WithoutRuntime.sig { params(notes: T::Array[Struck]).returns(T::Array[Struck]) }
        def without_runs(notes)
          quick = runs.flatten(1).group_by { |_, pitch, _| pitch }
          notes.reject do |note|
            time = @grid.time_of(note.at)
            quick.fetch(note.pitch, []).any? { |start, _, _| (start - time).abs < NEAR_RUN }
          end
        end
      end
    end
  end
end
