# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Checking
      # Another recording of the same song, at its own speed and in its own key, which can confirm
      # what was heard in the first, and say what it holds.
      class Second
        extend T::Sig

        # Frames in which a run may be early or late, how far on it is looked for at a time, and
        # how long it may take.
        LOOSE = 15
        STRIDE = 5
        EARLY = 8
        LONGEST = 45

        # Another arrangement often has the tune one or two octaves lower than a piano does. The nearest is most likely.
        LOWER = T.let({0 => 1.0, OCTAVE => 0.9, 2 * OCTAVE => 0.8}.freeze, T::Hash[Integer, Float])

        # How clearly a note has to start here.
        CLEAR = 0.3

        # Seconds that a note is listened to. A piano note says little about how long it is meant to be.
        LISTENED = 0.4

        # starts are the notes of the first recording, as seconds and pitches.
        T::Sig::WithoutRuntime.sig { params(ear: Sections::Ear, starts: T::Array[Alignment::Start]).void }
        def initialize(ear, starts:)
          @ear = ear
          @path = T.let(Alignment.new(starts, ear:), Alignment)
        end

        # Whether it is the same music at all. If not, it has nothing to say.
        T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
        def sure? = @path.sure?

        # Whether the same notes follow each other as quickly in the same place.
        T::Sig::WithoutRuntime.sig { params(run: Sections::Run).returns(T::Boolean) }
        def run?(run)
          middle = @ear.row_at(@path.time_of(run.fetch(0).first))
          (-LOOSE..LOOSE).step(STRIDE).any? { |by| follows?(run, from: middle + by) }
        end

        # How much of a note sounds here on average, from a second of the first recording on.
        T::Sig::WithoutRuntime.sig { params(pitch: Integer, from: Float).returns(Float) }
        def held(pitch, from:)
          first = @path.time_of(from)
          rows = @ear.row_at(first)..@ear.row_at(first + LISTENED)
          LOWER
            .map { |by, much|
              one = pitch + @path.up - by
              Sections::Ear::PITCHES.cover?(one) ? much * @ear.sound(one, rows:) : 0.0
            }
            .max
            .to_f
        end

        # Whether a note starts here too, at a second of the first recording, there or an octave away.
        T::Sig::WithoutRuntime.sig { params(pitch: Integer, at: Float).returns(T::Boolean) }
        def starts?(pitch, at:)
          row = @ear.row_at(@path.time_of(at))
          places = [0, OCTAVE, -OCTAVE].map { |by| pitch + @path.up + by }
          places.any? { |one| Sections::Ear::PITCHES.cover?(one) && @ear.struck(one, row:) > CLEAR }
        end

        private

        T::Sig::WithoutRuntime.sig { params(run: Sections::Run, from: Integer).returns(T::Boolean) }
        def follows?(run, from:)
          at = T.let(from - EARLY, Integer)
          run.all? do |_, pitch, _|
            row = after(pitch, row: at)
            at = row + 1 if row
            row && row <= from + LONGEST
          end
        end

        # The next time that a note starts, in any octave.
        T::Sig::WithoutRuntime.sig { params(pitch: Integer, row: Integer).returns(T.nilable(Integer)) }
        def after(pitch, row:)
          starts.fetch((pitch + @path.up) % OCTAVE, []).bsearch { |start| start >= row }
        end

        # Where each note name starts.
        T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, T::Array[Integer]]) }
        def starts
          @starts ||= T.let(
            Sections::Ear::PITCHES
              .flat_map { |pitch| @ear.starts(pitch).map { |row| [pitch % OCTAVE, row] } }
              .group_by(&:first)
              .transform_values { |same| same.map(&:last).sort },
            T.nilable(T::Hash[Integer, T::Array[Integer]])
          )
        end
      end
    end
  end
end
