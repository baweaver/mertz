# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Checking
      # The same place in two recordings of a song, which may be in other keys, at other speeds, and each have passages
      # that the other one hasn't.
      #
      # Source
      # - S. Ewert, M. Müller and P. Grosche, "High Resolution Audio Synchronization Using Chroma Onset
      #   Features", 2009. https://doi.org/10.1109/ICASSP.2009.4959972
      #
      # Method
      # Both recordings are cut into slices of a tenth of a second, and each slice has the names of the notes that start
      # in it. The way through both on which the most names start together is the best. A slice that only one of
      # them has costs a little.
      #
      # Why it was chosen
      # The way used to follow which notes sound, in slices of 0.4 seconds. Where the harmony stays, that says nothing
      # about the place. In 24 songs with piano that a computer played twice, with other instruments and in part at another
      # speed and in another key, 37 of 100 notes were found within 0.3 seconds. By what starts it is 99.
      class Alignment
        extend T::Sig

        # Seconds in a slice.
        SLICE = 0.1

        # What a start counts for in the slices next to its own, and how many slices on each side say how many starts
        # a name has by chance.
        BESIDE = 0.7
        AROUND = 25

        # What it costs to stay in one recording while the other goes on. Half as much or half again finds as many notes.
        WAITING = 0.1

        # The keys to try, by which notes they have altogether. In the right one the way is worth at least this many
        # times as much as in the next. In the 24 pairs it was 1.8 to 2.4 times, and never as much for two different songs.
        KEYS = 3
        SURE = 1.4

        # A note as its seconds and its pitch.
        Start = T.type_alias { [Float, Integer] }

        # How much of each name there is in each slice.
        Lines = T.type_alias { T::Array[T::Array[Float]] }

        # What the best way is worth, how many semitones it goes up, and its slices.
        Way = T.type_alias { [Float, Integer, T::Array[Integer]] }

        T::Sig::WithoutRuntime.sig { params(starts: T::Array[Start], ear: Sections::Ear).void }
        def initialize(starts, ear:)
          @names = T.let(names_of(starts), T::Array[T::Array[Integer]])
          heard = ear.starting_names(SLICE)
          @lines = T.let(heard.map { |line| standing_out(line) }, Lines)
          ways = keys_for(starts, heard:).map { |up| way(up) }.sort_by { |worth, up, _| [-worth, up] }
          best = T.must(ways.first)
          @worth = T.let(best.first, Float)
          @up = T.let(best[1], Integer)
          @path = T.let(best.last, T::Array[Integer])
          @next = T.let(T.must(ways[1]).first, Float)
        end

        # Semitones from the first recording up to the other, whichever way is shorter.
        T::Sig::WithoutRuntime.sig { returns(Integer) }
        def up = @up > OCTAVE / 2 ? @up - OCTAVE : @up

        # Whether they are the same music at all.
        T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
        def sure? = @worth > SURE * @next

        # Seconds in the other recording for seconds in the first.
        T::Sig::WithoutRuntime.sig { params(seconds: Float).returns(Float) }
        def time_of(seconds)
          slice = (seconds / SLICE).floor.clamp(0, @path.size - 1)
          (@path.fetch(slice) - slice) * SLICE + seconds
        end

        private

        T::Sig::WithoutRuntime.sig { params(starts: T::Array[Start]).returns(T::Array[T::Array[Integer]]) }
        def names_of(starts)
          last = starts.map(&:first).max || 0.0
          names = Array.new((last / SLICE).round + 1) { T.let([], T::Array[Integer]) }
          starts.each { |seconds, pitch| names.fetch((seconds / SLICE).round) << pitch % OCTAVE }
          names.map(&:uniq)
        end

        # What is more than chance around it.
        T::Sig::WithoutRuntime.sig { params(line: T::Array[Float]).returns(T::Array[Float]) }
        def standing_out(line)
          sums = line.each_with_object([0.0]) { |value, all| all << all.fetch(-1) + value }
          line.each_with_index.map do |value, at|
            first, last = [at - AROUND, 0].max, [at + AROUND + 1, line.size].min
            beside = [at.zero? ? 0.0 : line.fetch(at - 1), line[at + 1] || 0.0].max
            [value, BESIDE * beside].max - (sums.fetch(last) - sums.fetch(first)) / (last - first)
          end
        end

        T::Sig::WithoutRuntime.sig { params(starts: T::Array[Start], heard: Lines).returns(T::Array[Integer]) }
        def keys_for(starts, heard:)
          mine = starts.map { |_, pitch| pitch % OCTAVE }.tally
          theirs = heard.map { |line| line.sum(0.0) }
          (0...OCTAVE).max_by(KEYS) { |up|
            [mine.sum(0.0) { |name, count| count * theirs.fetch((name + up) % OCTAVE) }, -up]
          }
        end

        # The best way in a key. steps has a byte for each pair of slices, which says where the way came from.
        T::Sig::WithoutRuntime.sig { params(up: Integer).returns(Way) }
        def way(up)
          size = @lines.fetch(0).size
          before = Array.new(size + 1, 0.0)
          steps = @names.map do |names|
            bytes = "\0".b * (size + 1)
            before = onward(before, lines: names.map { |name| @lines.fetch((name + up) % OCTAVE) }, steps: bytes)
            bytes
          end

          last = (0..size).max_by { |at| before.fetch(at) }.to_i
          [before.fetch(last), up, followed(steps, last:)]
        end

        # What the ways are worth after one more slice of the first recording.
        T::Sig::WithoutRuntime.sig {
          params(before: T::Array[Float], lines: Lines, steps: String).returns(T::Array[Float])
        }
        def onward(before, lines:, steps:)
          left = 0.0
          found = together(lines, size: before.size - 1).each_with_index.map do |worth, at|
            both, stay = before.fetch(at) + worth, before.fetch(at + 1) - WAITING
            left -= WAITING
            if both >= stay && both >= left
              left = both
            else
              steps.setbyte(at + 1, stay >= left ? 1 : 2)
              left = [stay, left].max
            end

            left
          end

          found.unshift(0.0)
        end

        # What starts in each slice of the other recording. A chord counts for more than one note, but not as much as
        # its notes one by one.
        T::Sig::WithoutRuntime.sig { params(lines: Lines, size: Integer).returns(T::Array[Float]) }
        def together(lines, size:)
          return Array.new(size, 0.0) if lines.empty?
          return lines.fetch(0) if lines.one?

          many = Math.sqrt(lines.size)
          lines.transpose.map { |values| values.sum(0.0) / many }
        end

        # The slice of the other recording for each of the first.
        T::Sig::WithoutRuntime.sig { params(steps: T::Array[String], last: Integer).returns(T::Array[Integer]) }
        def followed(steps, last:)
          row, column = steps.size - 1, last
          path = Array.new(steps.size, 0)
          while row >= 0 && column.positive?
            step = steps.fetch(row).getbyte(column)
            path[row] = column - 1 unless step == 2
            row -= 1 unless step == 2
            column -= 1 unless step == 1
          end

          path
        end
      end
    end
  end
end
