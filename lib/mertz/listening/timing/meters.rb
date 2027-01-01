# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Timing
      # How many steps a measure has: its ticks for each, and how it is written.
      class Meter < T::Struct
        extend T::Sig

        const :steps, Integer
        const :ticks, Integer
        const :beats, Integer
        const :unit, Integer

        # Steps in a beat.
        T::Sig::WithoutRuntime.sig { returns(Integer) }
        def beat = Songs::Measure.beat_in(beats, unit) / ticks

        T::Sig::WithoutRuntime.sig { returns(String) }
        def to_s = "#{beats}/#{unit}"
      end

      # A section with its meter and its measures.
      class Part < T::Struct
        extend T::Sig

        const :section, Pulse::Section
        const :meter, Meter
        const :bars, T::Array[Barlines::Bar]

        # Quarter notes a minute.
        T::Sig::WithoutRuntime.sig { returns(Float) }
        def bpm
          BeatFinder::SECONDS_IN_MINUTE * meter.ticks / (section.length * BEAT)
        end

        T::Sig::WithoutRuntime.sig { returns(String) }
        def to_s = "#{meter} at #{bpm.round}"
      end

      # Finds the meter of every section, and what stands out in it.
      class Meters
        extend T::Sig

        # A bass starts lower than this.
        BASS = T.let((38..54), T::Range[Integer])

        # Frames after a start in which the chord before still rings, and the least to look at.
        SETTLING = 2
        LEAST = 3

        # A note that starts as clearly as this has a length worth counting, up to so many seconds.
        CLEAR = 0.3
        LONGEST = 2.0

        # In seconds. A quarter of a second more counts for much in a short note, and for little in a long
        # one.
        SHORT = 0.25

        # Steps after which a section may be like itself: more than a beat, and up to four measures.
        FIRST = 5
        LAST = 64

        T::Sig::WithoutRuntime.sig { params(ear: Sections::Ear, pulse: Pulse).void }
        def initialize(ear, pulse:)
          @ear = ear
          @pulse = pulse
        end

        T::Sig::WithoutRuntime.sig { returns(T::Array[Part]) }
        def parts
          @pulse.sections.map do |section|
            accents = accents_of(section)
            meter = MeterJudge.new(accents, length: section.length, likeness: likeness_of(section)).call
            sum = accents.transpose.map { |step| step.sum(0.0) }
            Part.new(section:, meter:, bars: Barlines.new(sum, meter:).call)
          end
        end

        # How much every step sounds like a beginning: by a bass, many notes, another chord, and a long
        # note.
        T::Sig::WithoutRuntime.sig { params(section: Pulse::Section).returns(MeterJudge::Accents) }
        def accents_of(section)
          rows = T.must(@pulse.times[section.from...section.to]).map { |time| @ear.row_at(time) }
          bass = rows.map { |row| BASS.map { |pitch| @ear.struck(pitch, row:) }.max || 0.0 }
          many = rows.map { |row|
            Sections::Ear::PITCHES.sum(0.0) { |pitch|
              @ear.struck(pitch, row:).then { |value| value > Sections::Ear::QUIET ? value : 0.0 }
            }
          }
          [bass, many, changes(rows), rows.map { |row| length_at(row) }].map { |list| standard(list) }
        end

        # How much a section is like itself after each number of steps, next to other numbers: the notes that
        # are struck in both places, as a share of all of them.
        T::Sig::WithoutRuntime.sig { params(section: Pulse::Section).returns(T::Array[Float]) }
        def likeness_of(section)
          steps = struck_in(section)
          sizes = steps.map { |notes| notes.values.sum(0.0) }
          last = [LAST, steps.size / 2].min
          return [] if last < FIRST

          found = (FIRST..last).map { |later|
            both = steps.zip(steps.drop(later)).first(steps.size - later).sum(0.0) { |one, other|
              shared(one, T.must(other))
            }
            both / [sizes.sum(0.0), Float::EPSILON].max * steps.size / (steps.size - later)
          }
          [*Array.new(FIRST, 0.0), *standard(found)]
        end

        private

        # The notes that start on each step, and how clearly.
        T::Sig::WithoutRuntime.sig { params(section: Pulse::Section).returns(T::Array[T::Hash[Integer, Float]]) }
        def struck_in(section)
          T.must(@pulse.times[section.from...section.to]).map do |time|
            row = @ear.row_at(time)
            Sections::Ear::PITCHES.to_h { |pitch| [pitch, @ear.struck(pitch, row:)] }.select { |_, value|
              value > Sections::Ear::QUIET
            }
          end
        end

        T::Sig::WithoutRuntime.sig {
          params(one: T::Hash[Integer, Float], other: T::Hash[Integer, Float]).returns(Float)
        }
        def shared(one, other) = one.sum(0.0) { |pitch, value| [value, other.fetch(pitch, 0.0)].min }

        # Of the longest note that starts there, in doublings.
        T::Sig::WithoutRuntime.sig { params(row: Integer).returns(Float) }
        def length_at(row)
          clear = Sections::Ear::PITCHES.select { |pitch| @ear.struck(pitch, row:) > CLEAR }
          longest = clear.map { |pitch| (@ear.fades(pitch, row:) - row) * Sections::Ear::STEP }.max || 0.0
          Math.log2(1 + [longest, LONGEST].min / SHORT)
        end

        # How different the harmony is from that of the step before.
        T::Sig::WithoutRuntime.sig { params(rows: T::Array[Integer]).returns(T::Array[Float]) }
        def changes(rows)
          names = rows.zip(rows.drop(1)).map { |row, stop|
            first = row + SETTLING
            @ear.names(first...[stop || first, first + LEAST].max)
          }
          alike = names.each_cons(2).map { |one, other|
            T.must(one).zip(T.must(other)).sum(0.0) { |a, b| a * T.must(b) }
          }
          [0.0, *alike.map { |value| 1 - value }]
        end

        # Moves the average to 0 and the usual distance from it to 1.
        T::Sig::WithoutRuntime.sig { params(list: T::Array[Float]).returns(T::Array[Float]) }
        def standard(list)
          mean = list.sum / list.size
          spread = Math.sqrt(list.sum { |value| (value - mean) ** 2 } / list.size)
          list.map { |value| spread.zero? ? 0.0 : (value - mean) / spread }
        end
      end
    end
  end
end
