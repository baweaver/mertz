# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Sections
      # How strongly each pitch starts and sounds in every frame, and which of those starts
      # are notes. NoteFinder is for one guitar, where every note has a sharp attack. In an
      # orchestra many start softly, so here a quiet start counts too if the sound grows with
      # it. Seven in ten of those were in a second recording of the same song, where chance
      # gives three.
      class Ear
        extend T::Sig

        PITCHES = T.let(Recognizer::LOWEST_PITCH..108, T::Range[Integer])
        STEP = BeatFinder::STEP

        # A clear start and how loud it has to be.
        CLEAR = 0.35
        CLEAR_SOUND = 0.3

        # The same for a quiet one, and how much louder than before.
        QUIET = 0.2
        QUIET_SOUND = 0.235
        GROWTH = 0.11

        # Enough to believe that a string was struck again while it rings.
        STRONG = 0.59

        # A note goes on until it is weaker than this for so many frames.
        FADED = 0.215
        PATIENCE = 9

        # Frames that make up the first tenth of a second, and those before a start.
        FIRST = 9
        BEFORE = T.let((3..7), T::Range[Integer])

        # Frames around a moment in which a start belongs to it.
        AROUND = T.let((-4..5), T::Range[Integer])

        # Starts weaker than this are noise when they are added up.
        NOISE = 0.15

        # Frames on each side whose average is the background.
        BACKGROUND = 9

        T::Sig::WithoutRuntime.sig { params(frames: T::Array[Frame]).void }
        def initialize(frames)
          frames = evenly(frames)
          @size = T.let(frames.size, Integer)
          @onsets = T.let(by_pitch(frames.map(&:onsets)), T::Array[T::Array[Float]])
          @sounding = T.let(by_pitch(frames.map(&:sounding)), T::Array[T::Array[Float]])
        end

        T::Sig::WithoutRuntime.sig { returns(Integer) }
        attr_reader :size

        T::Sig::WithoutRuntime.sig { params(time: Float).returns(Integer) }
        def row_at(time) = (time / STEP).round

        T::Sig::WithoutRuntime.sig { params(pitch: Integer, row: Integer).returns(Float) }
        def onset(pitch, row:) = row.between?(0, size - 1) ? T.must(row_of(@onsets, pitch)[row]) : 0.0

        # The strongest start around a moment.
        T::Sig::WithoutRuntime.sig { params(pitch: Integer, row: Integer).returns(Float) }
        def struck(pitch, row:)
          first = [row + AROUND.begin, 0].max
          row_of(@onsets, pitch)[first..row + AROUND.end]&.max || 0.0
        end

        # The most that a pitch sounds in some frames.
        T::Sig::WithoutRuntime.sig { params(pitch: Integer, rows: T::Range[Integer]).returns(Float) }
        def loudest(pitch, rows:) = row_of(@sounding, pitch)[[rows.begin, 0].max..rows.max]&.max || 0.0

        # The average over some frames. Before the first one there was silence.
        T::Sig::WithoutRuntime.sig { params(pitch: Integer, rows: T::Range[Integer]).returns(Float) }
        def sound(pitch, rows:)
          return 0.0 if rows.end.negative?

          inside = row_of(@sounding, pitch)[[rows.begin, 0].max..rows.max] || []
          inside.empty? ? 0.0 : inside.sum(0.0) / rows.count
        end

        T::Sig::WithoutRuntime.sig { params(pitch: Integer, row: Integer).returns(Float) }
        def loudness(pitch, row:) = sound(pitch, rows: row..row + FIRST - 1)

        # The frames in which a pitch starts. That may be the very first.
        T::Sig::WithoutRuntime.sig { params(pitch: Integer, least: Float).returns(T::Array[Integer]) }
        def starts(pitch, least: QUIET)
          line = row_of(@onsets, pitch)
          peaks = (0...size).select { |row|
            here = T.must(line[row])
            here >= least && here > onset(pitch, row: row - 1) && here >= onset(pitch, row: row + 1)
          }
          peaks.select { |row| note?(pitch, row:) }
        end

        # The last frame in which a note still sounds.
        T::Sig::WithoutRuntime.sig {
          params(pitch: Integer, row: Integer, before: T.nilable(Integer)).returns(Integer)
        }
        def fades(pitch, row:, before: nil)
          line = row_of(@sounding, pitch)
          last = row
          (row + 1...(before || size)).each do |at|
            last = at if T.must(line[at]) >= FADED
            break if at - last > PATIENCE
          end

          last
        end

        # How much starts in every frame, next to what goes on around it.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Float]) }
        def activity
          @activity ||= T.let(
            begin
              sums = Array.new(size) { |row| starting(row, least: NOISE) }
              sums.each_index.map { |row|
                near = sums[[row - BACKGROUND, 0].max..row + BACKGROUND] || []
                [sums.fetch(row) - near.sum(0.0) / near.size, 0.0].max
              }
            end,
            T.nilable(T::Array[Float])
          )
        end

        # Everything that starts in a frame, added up.
        T::Sig::WithoutRuntime.sig { params(row: Integer, least: Float).returns(Float) }
        def starting(row, least:)
          @onsets.sum(0.0) { |line| T.must(line[row]).then { |value| value > least ? value : 0.0 } }
        end

        # How strongly each note name starts in slices of so many seconds, one line for each name.
        T::Sig::WithoutRuntime.sig { params(slice: Float).returns(T::Array[T::Array[Float]]) }
        def starting_names(slice)
          slices = (0...size).group_by { |row| (row * STEP / slice).round }.values
          lines = Array.new(OCTAVE) { Array.new(slices.size, 0.0) }
          PITCHES.each do |pitch|
            line = lines.fetch(pitch % OCTAVE)
            slices.each_with_index do |rows, at|
              loudest = (row_of(@onsets, pitch)[rows.fetch(0)..rows.fetch(-1)] || []).max || 0.0
              line[at] = loudest if loudest >= NOISE && loudest > line.fetch(at)
            end
          end

          lines
        end

        # How much each note name sounds, adding up to a length of 1. After the last frame nothing does.
        T::Sig::WithoutRuntime.sig { params(rows: T::Range[Integer]).returns(T::Array[Float]) }
        def names(rows)
          names = Array.new(OCTAVE, 0.0)
          PITCHES.each do |pitch|
            heard = (row_of(@sounding, pitch)[rows] || []).select { |value| value > QUIET_SOUND }
            names[pitch % OCTAVE] += heard.sum
          end

          length = Math.sqrt(names.sum { |name| name * name })
          length.zero? ? names : names.map { |name| name / length }
        end

        private

        # One frame for each step, whichever is nearest. The recognizer hears two seconds at a time, and where two
        # stretches meet there is a bit more than a step's worth of them. Taken as they come, everything was a third
        # of a second late after a minute.
        T::Sig::WithoutRuntime.sig { params(frames: T::Array[Frame]).returns(T::Array[Frame]) }
        def evenly(frames)
          first, last = frames.first, frames.last
          return frames unless first && last

          at = 0
          (0..((last.time - first.time) / STEP).round).map do |row|
            time = first.time + row * STEP
            at += 1 while at + 1 < frames.size && nearer?(T.must(frames[at + 1]), T.must(frames[at]), time)
            T.must(frames[at])
          end
        end

        T::Sig::WithoutRuntime.sig { params(one: Frame, other: Frame, time: Float).returns(T::Boolean) }
        def nearer?(one, other, time) = (one.time - time).abs < (other.time - time).abs

        T::Sig::WithoutRuntime.sig { params(rows: T::Array[T::Array[Float]]).returns(T::Array[T::Array[Float]]) }
        def by_pitch(rows)
          PITCHES.map { |pitch| rows.map { |row| T.must(row[pitch - Recognizer::LOWEST_PITCH]) } }
        end

        T::Sig::WithoutRuntime.sig {
          params(lines: T::Array[T::Array[Float]], pitch: Integer).returns(T::Array[Float])
        }
        def row_of(lines, pitch) = T.must(lines[pitch - PITCHES.begin])

        T::Sig::WithoutRuntime.sig { params(pitch: Integer, row: Integer).returns(T::Boolean) }
        def note?(pitch, row:)
          onset, loud = onset(pitch, row:), loudness(pitch, row:)
          before = sound(pitch, rows: row - BEFORE.end..row - BEFORE.begin)
          if before > CLEAR_SOUND
            return onset >= CLEAR && (onset > STRONG || loud - before > GROWTH / 2)
          end

          onset >= CLEAR ? loud >= CLEAR_SOUND : loud >= QUIET_SOUND && loud - before >= GROWTH
        end
      end
    end
  end
end
