# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Solo
      # Which octave each note of an accompanying voice goes to, so that the voice stays one line.
      #
      # Between a tune and a bass there is seldom room for all that two hands play. Put into that gap one by one,
      # the notes of a voice end up in different octaves, and nobody hears a voice any more. So the octaves of a
      # line are chosen all together: it stays in its register, and leaves out a note that sticks out, or
      # goes to another octave where many do.
      class Registers
        extend T::Sig

        # Whether a pitch fits there.
        Room = T.type_alias { T.proc.params(tick: Integer, pitch: Integer).returns(T::Boolean) }

        # What a line costs so far, its octave, and its pitches, with nil for a note that is left out.
        Path = T.type_alias { [Float, T.nilable(Integer), T::Array[T.nilable(Integer)]] }

        OCTAVES = T.let((-3..3).to_a.freeze, T::Array[Integer])

        # What it costs to go to the next octave in the middle of a line, and to leave a note out. A note that
        # sticks out would need two turns, so it goes. Of two in a row that need it, both are moved.
        TURN = 20.0
        OUT = 30.0

        # What a turn costs after a rest.
        AT_REST = 5.0

        # What an octave away from where it was written costs a note.
        AWAY = 1.0

        # In ticks: after a longer wait a line starts anew.
        REST = 96

        sig { params(fits: Room).void }
        def initialize(&fits)
          @fits = fits
        end

        # The pitch for each note of a line, or nil.
        sig { params(line: T::Array[Span]).returns(T::Array[T.nilable(Integer)]) }
        def call(line)
          paths = T.let([[0.0, nil, []]], T::Array[Path])
          line.each_with_index do |(start, _, pitch), index|
            rested = index.zero? || start - T.must(line[index - 1])[1] > REST
            paths = onward(paths, start:, pitch:, turn: rested ? AT_REST : TURN)
          end

          T.must(paths.min_by(&:first)).last
        end

        private

        # The cheapest path to each octave. A line that leaves a note out stays where it was.
        sig { params(paths: T::Array[Path], start: Integer, pitch: Integer, turn: Float).returns(T::Array[Path]) }
        def onward(paths, start:, pitch:, turn:)
          fitting = OCTAVES.select { |octave| @fits.call(start, pitch + OCTAVE * octave) }
          moved = fitting.map { |octave|
            price = -> (path) { path.first + (path[1] ? turn * (path[1] - octave).abs : 0.0) }
            best = T.must(paths.min_by(&price))
            [price.call(best) + AWAY * octave.abs, octave, [*best.last, pitch + OCTAVE * octave]]
          }
          silent = paths.map { |cost, octave, pitches| [cost + OUT, octave, [*pitches, nil]] }
          [*moved, *silent].group_by { |path| path[1] }.values.map { |same| T.must(same.min_by(&:first)) }
        end
      end
    end
  end
end
