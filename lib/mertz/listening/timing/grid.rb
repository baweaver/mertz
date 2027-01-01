# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Timing
      # Lays the steps of every section out in measures, with a short one where a section starts
      # or stops in the middle, and turns places among the steps into ticks and back.
      class Grid
        extend T::Sig

        # The tempo is that of so many measures together, so it breathes without stumbling.
        TOGETHER = 4

        # What is left at the end of a section has a tempo of its own if it is at least so many measures long.
        LEFT_OVER = 2

        # A tempo has to change by this share to be written.
        CHANGE = 0.02

        T::Sig::WithoutRuntime.sig { params(times: T::Array[Float], parts: T::Array[Part]).void }
        def initialize(times, parts:)
          @times = times
          @parts = parts
          @ticks = T.let(Array.new(times.size + 1, 0), T::Array[Integer])
          @meters = T.let([], T::Array[[Integer, Integer, Integer]])
          @tempos = T.let([], T::Array[[Float, Float]])
          @finish = T.let(parts.reduce(0) { |tick, part| lay(part, tick:) }, Integer)
        end

        T::Sig::WithoutRuntime.sig { returns(T::Array[[Integer, Integer, Integer]]) }
        attr_reader :meters

        T::Sig::WithoutRuntime.sig { returns(T::Array[[Float, Float]]) }
        attr_reader :tempos

        # The tick after the last step.
        T::Sig::WithoutRuntime.sig { returns(Integer) }
        attr_reader :finish

        # How long a step lasts there, in seconds.
        T::Sig::WithoutRuntime.sig { params(step: T.any(Integer, Float)).returns(Float) }
        def length_at(step)
          at = step.floor.clamp(0, @times.size - 2)
          T.must(@times[at + 1]) - T.must(@times[at])
        end

        # Seconds, for a place that may lie between two steps.
        T::Sig::WithoutRuntime.sig { params(step: T.any(Integer, Float)).returns(Float) }
        def time_of(step)
          at = step.floor.clamp(0, @times.size - 2)
          T.must(@times[at]) + (step - at).to_f * length_at(at)
        end

        # How many steps a measure has there.
        T::Sig::WithoutRuntime.sig { params(step: Float).returns(Integer) }
        def measure_at(step)
          part = @parts.reverse_each.find { |one| one.section.from <= step } || T.must(@parts.first)
          part.meter.steps
        end

        # The place among the steps.
        T::Sig::WithoutRuntime.sig { params(time: Float).returns(Float) }
        def step_at(time)
          after = (@times.bsearch_index { |one| one > time } || @times.size - 1).clamp(1, @times.size - 1)
          before = after - 1
          before + (time - T.must(@times[before])) / length_at(before)
        end

        T::Sig::WithoutRuntime.sig { params(step: T.any(Integer, Float)).returns(Integer) }
        def tick_of(step)
          at = step.floor.clamp(0, last_step - 1)
          first = T.must(@ticks[at])
          (first + (T.must(@ticks[at + 1]) - first) * (step - at).to_f.clamp(0.0, 1.0)).round
        end

        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(Float) }
        def time_at(tick)
          at = ((@ticks[0..last_step] || []).bsearch_index { |one| one > tick } || last_step) - 1
          at = at.clamp(0, last_step - 1)
          first = T.must(@ticks[at])
          long = T.must(@ticks[at + 1]) - first
          time_of(at + (long.zero? ? 0.0 : (tick - first).fdiv(long)))
        end

        # The steps between two ticks.
        T::Sig::WithoutRuntime.sig { params(from: Integer, to: Integer).returns(T::Array[Integer]) }
        def steps_between(from, to)
          (0...last_step).select { |step| T.must(@ticks[step]) > from && T.must(@ticks[step]) < to }
        end

        private

        T::Sig::WithoutRuntime.sig { returns(Integer) }
        def last_step = [T.must(@parts.last).section.to, @times.size - 1].min

        # Returns the tick after the section.
        T::Sig::WithoutRuntime.sig { params(part: Part, tick: Integer).returns(Integer) }
        def lay(part, tick:)
          meter = part.meter
          groups_of(part).each do |bars|
            from = part.section.from + T.must(bars.first).from
            played = bars.sum { |bar| edge?(bar, part:) ? bar.size : meter.steps }
            write_tempo(from:, to: from + bars.sum(&:size), ticks: played * meter.ticks, tick:)
            bars.each { |bar| tick = lay_bar(bar, meter:, at: part.section.from + bar.from, tick:) }
          end

          tick
        end

        # The measures that have a tempo together.
        T::Sig::WithoutRuntime.sig { params(part: Part).returns(T::Array[T::Array[Barlines::Bar]]) }
        def groups_of(part)
          *whole, last = part.bars.each_slice(TOGETHER).to_a
          return [T.must(last)] if whole.empty?
          return [*whole, T.must(last)] if T.must(last).sum(&:size) >= LEFT_OVER * part.meter.steps

          [*whole[0...-1], T.must(whole.last) + T.must(last)]
        end

        # The first and the last measure of a section may be only partly there. Rests fill them up, but nobody played
        # those, so they don't count for the tempo.
        T::Sig::WithoutRuntime.sig { params(bar: Barlines::Bar, part: Part).returns(T::Boolean) }
        def edge?(bar, part:) = bar.size < part.meter.steps && [part.bars.first, part.bars.last].include?(bar)

        # What is left of a measure at the start of a section ends with a barline.
        T::Sig::WithoutRuntime.sig {
          params(bar: Barlines::Bar, meter: Meter, at: Integer, tick: Integer).returns(Integer)
        }
        def lay_bar(bar, meter:, at:, tick:)
          steps = steps_of(bar, meter:)
          rest = bar.from.zero? ? steps - T.must(bar.places.last) - 1 : 0
          write_meter(meter, steps:, tick:)
          bar.places.each_with_index { |place, step| @ticks[at + step] = tick + (rest + place) * meter.ticks }
          @ticks[at + bar.size] = tick + steps * meter.ticks
          tick + steps * meter.ticks
        end

        # As many as a measure has, or for a part of one as many as fill its beats. Otherwise all that
        # comes after it would be off the beat.
        T::Sig::WithoutRuntime.sig { params(bar: Barlines::Bar, meter: Meter).returns(Integer) }
        def steps_of(bar, meter:)
          return meter.steps if (bar.size - meter.steps).abs <= 1

          bar.size.fdiv(meter.beat).ceil * meter.beat
        end

        T::Sig::WithoutRuntime.sig { params(meter: Meter, steps: Integer, tick: Integer).void }
        def write_meter(meter, steps:, tick:)
          beats = meter.beats * steps / meter.steps
          @meters << [tick, beats, meter.unit] if @meters.last&.drop(1) != [beats, meter.unit]
        end

        T::Sig::WithoutRuntime.sig { params(from: Integer, to: Integer, ticks: Integer, tick: Integer).void }
        def write_tempo(from:, to:, ticks:, tick:)
          beats = ticks.fdiv(BEAT)
          bpm = (BeatFinder::SECONDS_IN_MINUTE * beats / (time_of(to) - time_of(from))).round(1).to_f
          before = @tempos.last&.last
          @tempos << [tick.to_f, bpm] if before.nil? || (before / bpm - 1).abs > CHANGE
        end
      end
    end
  end
end
