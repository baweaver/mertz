# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Checking
      # Answers for a tab from the recording it was made of: whether a note is there, and
      # whether anything goes on where the tab is still.
      class Witness
        extend T::Sig
        include Judging::Oddities::Knowing

        # How much of a note has to sound, and how much of that a semitone next to it may be.
        THERE = 0.2
        SHADOW = 1.8

        # Frames around a moment in which its notes sound, the loudest of which count.
        SOUNDING = T.let((-4..10), T::Range[Integer])

        # Something starts where this much does, more than three frames away on either side.
        STARTS = 0.35
        APART = 3

        # Frames next to a moment that belong to it.
        EDGE = 8

        # shift is how many semitones the tab is above the recording.
        T::Sig::WithoutRuntime.sig { params(reading: Sections::Reading, shift: Integer).void }
        def initialize(reading, shift:)
          @ear = T.let(reading.ear, Sections::Ear)
          @grid = T.let(reading.grid, Timing::Grid)
          @shift = shift
        end

        # A witness for a tab in any key.
        T::Sig::WithoutRuntime.sig { params(reading: Sections::Reading, tab: Tabs::Tab).returns(Witness) }
        def self.for(reading, tab:)
          names = reading.song.notes.group_by { |start, _, _| start.to_i }
          names = names.transform_values { |notes| notes.map { |_, _, pitch| pitch % OCTAVE } }
          shift = (0...OCTAVE).max_by { |by|
            tab.steps.sum { |step|
              step.shape.pitches.count { |pitch| names.fetch(step.tick, []).include?((pitch - by) % OCTAVE) }
            }
          }
          new(reading, shift: T.must(shift))
        end

        T::Sig::WithoutRuntime.sig { returns(Integer) }
        attr_reader :shift

        # A note is there if it is clear, and not just the shadow of the semitone next to it.
        T::Sig::WithoutRuntime.sig { override.params(tick: Integer, pitch: Integer).returns(T::Boolean) }
        def there?(tick, pitch:)
          here, above, below = [0, 1, -1].map { |by| amount(tick, pitch: pitch + by) }
          T.must(here) > THERE && T.must(here) * SHADOW > [T.must(above), T.must(below)].max
        end

        # Whether a note begins about then, in any octave.
        T::Sig::WithoutRuntime.sig { params(tick: Integer, pitch: Integer).returns(T::Boolean) }
        def starts?(tick, pitch:)
          row = @ear.row_at(@grid.time_at(tick))
          octaves(pitch).any? { |other|
            [row, row - Sections::Ear::PATIENCE, row + Sections::Ear::PATIENCE].any? { |at|
              @ear.struck(other, row: at) >= Sections::Ear::QUIET
            }
          }
        end

        # How many things start between two moments.
        T::Sig::WithoutRuntime.sig { override.params(from: Integer, to: Integer).returns(Integer) }
        def starts_between(from, to)
          first, last = [from, to].map { |tick| @ear.row_at(@grid.time_at(tick)) }
          starts.count { |row| row > T.must(first) + EDGE && row < T.must(last) - EDGE }
        end

        # The frames in which something starts.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
        def starts
          @starts ||= T.let(
            begin
              sums = Array.new(@ear.size) { |row| @ear.starting(row, least: Sections::Ear::CLEAR) }
              (APART...sums.size - APART).select { |row|
                here = sums.fetch(row)
                here >= STARTS &&
                  here > sums.fetch(row - APART) &&
                  here == (sums[row - APART..row + APART] || []).max
              }
            end,
            T.nilable(T::Array[Integer])
          )
        end

        private

        # The same note in the recording, wherever the tab has moved it.
        T::Sig::WithoutRuntime.sig { params(pitch: Integer).returns(T::Array[Integer]) }
        def octaves(pitch) = Sections::Ear::PITCHES.select { |other| ((other - pitch + @shift) % OCTAVE).zero? }

        # How much a note sounds at a moment, in any octave.
        T::Sig::WithoutRuntime.sig { params(tick: Integer, pitch: Integer).returns(Float) }
        def amount(tick, pitch:)
          row = @ear.row_at(@grid.time_at(tick))
          rows = (row + SOUNDING.begin..row + SOUNDING.end)
          octaves(pitch).map { |other| @ear.sound(other, rows:) }.max || 0.0
        end
      end
    end
  end
end
