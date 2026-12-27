# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Checking
      # Another recording of the same song, at its own speed and in its own key, which can confirm
      # what was heard in the first.
      class Second
        extend T::Sig

        # Frames in which a run may be early or late, how far on it is looked for at a time, and
        # how long it may take.
        LOOSE = 25
        STRIDE = 5
        EARLY = 8
        LONGEST = 45

        # Frames on each side of a note when finding the key, and how clear a note is for that.
        NEAR = 35
        CLEAR = 0.5

        # notes are those of the first recording, and grid says when they are.
        sig { params(ear: Sections::Ear, notes: T::Array[Sections::Struck], grid: Timing::Grid).void }
        def initialize(ear, notes:, grid:)
          @path = T.let(Alignment.new(moments(notes, grid:), ear:), Alignment)
          starts = Sections::Ear::PITCHES.flat_map { |pitch| ear.starts(pitch).map { |row| [pitch % OCTAVE, row] } }
          @starts = T.let(
            starts.group_by(&:first).transform_values { |same| same.map(&:last).sort },
            T::Hash[Integer, T::Array[Integer]]
          )
          @shift = T.let(shift_for(notes.select { |note| note.onset > CLEAR }, grid:), Integer)
        end

        # Whether the same notes follow each other as quickly in the same place.
        sig { params(run: Sections::Run).returns(T::Boolean) }
        def run?(run)
          middle = (@path.time_of(run.fetch(0).first) / Sections::Ear::STEP).round
          (-LOOSE..LOOSE).step(STRIDE).any? { |by| follows?(run, from: middle + by) }
        end

        private

        sig { params(run: Sections::Run, from: Integer).returns(T::Boolean) }
        def follows?(run, from:)
          at = T.let(from - EARLY, Integer)
          run.all? do |_, pitch, _|
            row = after(pitch, row: at)
            at = row + 1 if row
            row && row <= from + LONGEST
          end
        end

        # The next time that a note starts, in any octave.
        sig { params(pitch: Integer, row: Integer, shift: Integer).returns(T.nilable(Integer)) }
        def after(pitch, row:, shift: @shift)
          @starts.fetch((pitch + shift) % OCTAVE, []).bsearch { |start| start >= row }
        end

        # Semitones from the first recording to this one.
        sig { params(notes: T::Array[Sections::Struck], grid: Timing::Grid).returns(Integer) }
        def shift_for(notes, grid:)
          rows = notes.map { |note| [note.pitch, (@path.time_of(grid.time_of(note.at)) / Sections::Ear::STEP).round] }
          found = (0...OCTAVE).max_by { |shift|
            rows.count { |pitch, row|
              start = after(pitch, row: row - NEAR, shift:)
              start && start <= row + NEAR
            }
          }
          T.must(found)
        end

        # What an alignment looks at, which is only when notes sound.
        sig { params(notes: T::Array[Sections::Struck], grid: Timing::Grid).returns(Judging::Oddities::Moments) }
        def moments(notes, grid:)
          measure = T.must(Songs::Measure.count([], finish: 1).first)
          notes.group_by(&:at).sort.map do |at, together|
            struck = together.map { |note| Judging::Oddities::Note.new(pitch: note.pitch, stop: 1, tune: false) }
            Judging::Oddities::Moment.new(tick: 0, seconds: grid.time_of(at), measure:, notes: struck)
          end
        end
      end
    end
  end
end
