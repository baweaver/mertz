# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Sections
      # How many steps a measure has: its ticks for each, and how it is written.
      class Meter < T::Struct
        extend T::Sig

        const :steps, Integer
        const :ticks, Integer
        const :beats, Integer
        const :unit, Integer

        # Steps in a beat.
        sig { returns(Integer) }
        def beat = Arranging::Measure.beat_in(beats, unit) / ticks

        sig { returns(String) }
        def to_s = "#{beats}/#{unit}"
      end

      # A section with its meter and its measures.
      class Part < T::Struct
        extend T::Sig

        const :section, Pulse::Section
        const :meter, Meter
        const :bars, T::Array[Barlines::Bar]

        # Quarter notes a minute.
        sig { returns(Float) }
        def bpm
          BeatFinder::SECONDS_IN_MINUTE * meter.ticks / (section.length * Arranging::BEAT)
        end

        sig { returns(String) }
        def to_s = "#{meter} at #{bpm.round}"
      end

      # Finds the meter of every section. In the right one, what stands out in a measure is
      # what stands out in the next.
      class Meters
        extend T::Sig

        # Steps shorter than this many seconds are sixteenths, and others eighths.
        SIXTEENTH = 0.185
        QUICK = T.let(
          [
            Meter.new(steps: 16, ticks: 12, beats: 4, unit: 4),
            Meter.new(steps: 12, ticks: 12, beats: 3, unit: 4),
            Meter.new(steps: 6, ticks: 24, beats: 6, unit: 8)
          ].freeze,
          T::Array[Meter]
        )

        # The same number of steps can be two groups or three. Steps in a measure => how it is
        # written if its middle stands out, and if its thirds do.
        GROUPS = T.let(
          {
            12 => [
              Meter.new(steps: 12, ticks: 12, beats: 6, unit: 8),
              Meter.new(steps: 12, ticks: 12, beats: 3, unit: 4)
            ],
            6 => [Meter.new(steps: 6, ticks: 24, beats: 6, unit: 8), Meter.new(steps: 6, ticks: 24, beats: 3, unit: 4)]
          }.freeze,
          T::Hash[Integer, [Meter, Meter]]
        )
        SLOW = T.let(
          [
            Meter.new(steps: 8, ticks: 24, beats: 4, unit: 4),
            Meter.new(steps: 6, ticks: 24, beats: 6, unit: 8)
          ].freeze,
          T::Array[Meter]
        )

        # What it is worth that measures are alike, and that their first steps stand out.
        ALIKE = T.let(1 / 3.0, Float)
        STANDS_OUT = 0.25

        # A bass starts lower than this.
        BASS = T.let((38..54), T::Range[Integer])

        # Frames after a start in which the chord before still rings, and the least to look at.
        SETTLING = 2
        LEAST = 3

        sig { params(ear: Ear, pulse: Pulse).void }
        def initialize(ear, pulse:)
          @ear = ear
          @pulse = pulse
        end

        sig { returns(T::Array[Part]) }
        def parts = @pulse.sections.map { |section| part(section) }

        private

        sig { params(section: Pulse::Section).returns(Part) }
        def part(section)
          accents = accents_of(section)
          tried = (section.length < SIXTEENTH ? QUICK : SLOW).map { |meter|
            [ALIKE * likeness(accents, by: meter.steps) + STANDS_OUT * clearest(accents, meter:), meter]
          }
          _, meter = T.must(tried.max_by(&:first))
          meter = grouped(accents, meter:, starts: Barlines.new(accents, meter:).starts)
          Part.new(section:, meter:, bars: Barlines.new(accents, meter:).call)
        end

        # In two or in three, whichever stands out.
        sig { params(accents: T::Array[Float], meter: Meter, starts: T::Array[Integer]).returns(Meter) }
        def grouped(accents, meter:, starts:)
          two, three = GROUPS[meter.steps]
          return meter unless two && three

          strength = lambda { |place|
            mine = starts.filter_map { |start| accents[start + place] }
            mine.sum(0.0) / [mine.size, 1].max
          }
          thirds = [1, 2].sum(0.0) { |third| strength.call(third * meter.steps / 3) } / 2
          strength.call(meter.steps / 2) >= thirds ? two : three
        end

        # How alike the accents are to themselves a measure later.
        sig { params(accents: T::Array[Float], by: Integer).returns(Float) }
        def likeness(accents, by:)
          later = accents.drop(by)
          return 0.0 if later.empty?

          later.zip(accents).sum(0.0) { |now, before| now * T.must(before) } / later.size
        end

        # By how much the step of a measure stands out that does so the most.
        sig { params(accents: T::Array[Float], meter: Meter).returns(Float) }
        def clearest(accents, meter:)
          tried = (0...[meter.steps, accents.size].min).map { |first|
            mine = (first...accents.size).step(meter.steps).map { |at| T.must(accents[at]) }
            mine.sum(0.0) / mine.size
          }
          tried.max || 0.0
        end

        # How much every step sounds like a beginning: a bass, many notes, another chord.
        sig { params(section: Pulse::Section).returns(T::Array[Float]) }
        def accents_of(section)
          rows = T.must(@pulse.times[section.from...section.to]).map { |time| @ear.row_at(time) }
          bass = rows.map { |row| BASS.map { |pitch| @ear.struck(pitch, row:) }.max || 0.0 }
          many = rows.map { |row|
            Ear::PITCHES.sum(0.0) { |pitch|
              @ear.struck(pitch, row:).then { |value| value > Ear::QUIET ? value : 0.0 }
            }
          }
          [bass, many, changes(rows)].map { |list| standard(list) }.transpose.map { |step| step.sum(0.0) }
        end

        # How different the harmony is from that of the step before.
        sig { params(rows: T::Array[Integer]).returns(T::Array[Float]) }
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
        sig { params(list: T::Array[Float]).returns(T::Array[Float]) }
        def standard(list)
          mean = list.sum / list.size
          spread = Math.sqrt(list.sum { |value| (value - mean) ** 2 } / list.size)
          list.map { |value| spread.zero? ? 0.0 : (value - mean) / spread }
        end
      end
    end
  end
end
