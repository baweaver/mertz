# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Sections
      # Lays the steps of every section out in measures, with a short one where a section stops
      # in the middle, and turns places among the steps into ticks and back.
      class Grid
        extend T::Sig

        # The tempo is that of so many measures together, so it breathes without stumbling.
        TOGETHER = 4

        # A tempo has to change by this share to be written.
        CHANGE = 0.02

        # What a sixteenth and an eighth are called in a meter.
        SIXTEENTHS = 16
        EIGHTHS = 8

        sig { params(times: T::Array[Float], parts: T::Array[Part]).void }
        def initialize(times, parts:)
          @times = times
          @parts = parts
          @ticks = T.let(Array.new(times.size + 1, 0), T::Array[Integer])
          @meters = T.let([], T::Array[[Integer, Integer, Integer]])
          @tempos = T.let([], T::Array[[Float, Float]])
          @finish = T.let(parts.reduce(0) { |tick, part| lay(part, tick:) }, Integer)
        end

        sig { returns(T::Array[[Integer, Integer, Integer]]) }
        attr_reader :meters

        sig { returns(T::Array[[Float, Float]]) }
        attr_reader :tempos

        # The tick after the last step.
        sig { returns(Integer) }
        attr_reader :finish

        # How long a step lasts there, in seconds.
        sig { params(step: T.any(Integer, Float)).returns(Float) }
        def length_at(step)
          at = step.floor.clamp(0, @times.size - 2)
          T.must(@times[at + 1]) - T.must(@times[at])
        end

        # Seconds, for a place that may lie between two steps.
        sig { params(step: T.any(Integer, Float)).returns(Float) }
        def time_of(step)
          at = step.floor.clamp(0, @times.size - 2)
          T.must(@times[at]) + (step - at).to_f * length_at(at)
        end

        # How many steps a measure has there.
        sig { params(step: Float).returns(Integer) }
        def measure_at(step)
          part = @parts.reverse_each.find { |one| one.section.from <= step } || T.must(@parts.first)
          part.meter.steps
        end

        # The place among the steps.
        sig { params(time: Float).returns(Float) }
        def step_at(time)
          after = (@times.bsearch_index { |one| one > time } || @times.size - 1).clamp(1, @times.size - 1)
          before = after - 1
          before + (time - T.must(@times[before])) / length_at(before)
        end

        sig { params(step: T.any(Integer, Float)).returns(Integer) }
        def tick_of(step)
          at = step.floor.clamp(0, last_step - 1)
          first = T.must(@ticks[at])
          (first + (T.must(@ticks[at + 1]) - first) * (step - at).to_f.clamp(0.0, 1.0)).round
        end

        sig { params(tick: Integer).returns(Float) }
        def time_at(tick)
          at = ((@ticks[0..last_step] || []).bsearch_index { |one| one > tick } || last_step) - 1
          at = at.clamp(0, last_step - 1)
          first = T.must(@ticks[at])
          long = T.must(@ticks[at + 1]) - first
          time_of(at + (long.zero? ? 0.0 : (tick - first).fdiv(long)))
        end

        # The steps between two ticks.
        sig { params(from: Integer, to: Integer).returns(T::Array[Integer]) }
        def steps_between(from, to)
          (0...last_step).select { |step| T.must(@ticks[step]) > from && T.must(@ticks[step]) < to }
        end

        private

        sig { returns(Integer) }
        def last_step = [T.must(@parts.last).section.to, @times.size - 1].min

        # Returns the tick after the section.
        sig { params(part: Part, tick: Integer).returns(Integer) }
        def lay(part, tick:)
          at = part.section.from
          sizes = sizes_of(part)
          sizes.each_with_index do |size, index|
            write_meter(part.meter, size:, tick:)
            span = T.must(sizes[index, TOGETHER]).sum
            write_tempo(part.meter, from: at, to: at + span, tick:) if (index % TOGETHER).zero?
            (0..size).each { |step| @ticks[at + step] = tick + step * part.meter.ticks }
            tick += size * part.meter.ticks
            at += size
          end

          tick
        end

        # The steps in each measure of a section.
        sig { params(part: Part).returns(T::Array[Integer]) }
        def sizes_of(part)
          steps = part.section.to - part.section.from - part.first
          whole, left = steps.divmod(part.meter.steps)
          [part.first, *Array.new(whole, part.meter.steps), left].reject(&:zero?)
        end

        sig { params(meter: Meter, size: Integer, tick: Integer).void }
        def write_meter(meter, size:, tick:)
          short = [size, meter.ticks == Arranging::EIGHTH ? EIGHTHS : SIXTEENTHS]
          beats, unit = size == meter.steps ? [meter.beats, meter.unit] : short
          @meters << [tick, beats, unit] if @meters.last&.drop(1) != [beats, unit]
        end

        sig { params(meter: Meter, from: Integer, to: Integer, tick: Integer).void }
        def write_tempo(meter, from:, to:, tick:)
          to = [to, @times.size - 1].min
          return if to <= from

          beats = (to - from) * meter.ticks.fdiv(Arranging::BEAT)
          bpm = (BeatFinder::SECONDS_IN_MINUTE * beats / (T.must(@times[to]) - T.must(@times[from]))).round(1).to_f
          before = @tempos.last&.last
          @tempos << [tick.to_f, bpm] if before.nil? || (before / bpm - 1).abs > CHANGE
        end
      end
    end
  end
end
