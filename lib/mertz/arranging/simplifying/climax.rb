# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Simplifying
      # Finds the high point of a tab: a few measures where it is loudest, the tune is highest
      # and the writing is fullest, compared with the rest of the piece.
      class Climax
        extend T::Sig

        # How much each of these says about where the high point is.
        LOUDNESS = 1.0
        HEIGHT = 1.0
        FULLNESS = 0.7

        # The share of a piece that a high point takes up, and how few or many measures.
        SHARE = 0.1
        LENGTH = T.let(2..8, T::Range[Integer])

        # The share of a piece that counts as its opening, which isn't the high point however
        # loud it is.
        OPENING = 0.125

        # A piece with fewer measures is over too soon to have one.
        SHORTEST = 8

        # How far above the rest it has to stand out, in standard deviations added up.
        CONTRAST = 1.2

        # From soft to loud.
        DYNAMICS = T.let(Songs::Dynamics::USUAL.keys.freeze, T::Array[String])

        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).void }
        def initialize(tab)
          @tab = tab
          @measures = T.let(tab.measures, T::Array[Songs::Measure])
        end

        # The numbers of its first and last measure, or nil if nothing stands out.
        T::Sig::WithoutRuntime.sig { returns(T.nilable(T::Range[Integer])) }
        def measures
          return if @measures.size < SHORTEST

          length = (SHARE * @measures.size).round.clamp(LENGTH)
          # Of two that are as good, the later one.
          loud = standard(loudness)
          windows = scores.each_cons(length).with_index.reject { |_, index|
            index < OPENING * @measures.size || T.must(loud[index, length]).sum.negative?
          }
          best = windows.max_by { |window, index| [window.sum, index] } or return
          window, index = best
          return if window.sum / length < CONTRAST

          T.must(@measures[index]).number..T.must(@measures[index + length - 1]).number
        end

        private

        # How much each measure stands out.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Float]) }
        def scores
          loud, high, full = [loudness, heights, fullness].map { |values| standard(values) }
          T.must(loud).zip(T.must(high), T.must(full)).map { |one, other, third|
            LOUDNESS * one + HEIGHT * T.must(other) + FULLNESS * T.must(third)
          }
        end

        # In standard deviations from the average.
        T::Sig::WithoutRuntime.sig { params(values: T::Array[Float]).returns(T::Array[Float]) }
        def standard(values)
          mean = values.sum / values.size
          spread = Math.sqrt(values.sum { |value| (value - mean) ** 2 } / values.size)
          spread.zero? ? values.map { 0.0 } : values.map { |value| (value - mean) / spread }
        end

        # The dynamic that holds in each measure. What comes before the first one counts as
        # quiet, and without any they are all the same.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Float]) }
        def loudness
          marks = @tab.markings.cues.select(&:dynamic).sort_by(&:tick)
          quietest = marks.filter_map { |cue| DYNAMICS.index(cue.dynamic) }.min || 0
          @measures.map do |measure|
            mark = marks.reverse_each.find { |cue| cue.tick < measure.stop }
            (DYNAMICS.index(mark&.dynamic) || quietest).to_f
          end
        end

        # The top of the tune in each measure. Where it rests, the last one still counts.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Float]) }
        def heights
          top = T.must(steps.values.flatten.map { |step| step.ends.keys.max }.compact.min)
          @measures.map { |measure|
            top = steps.fetch(measure, []).filter_map { |step| step.ends.keys.max }.max || top
            top.to_f
          }
        end

        # How many notes are struck together. Fast notes one by one aren't fuller than a slow
        # chord.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Float]) }
        def fullness
          @measures.map { |measure|
            sizes = steps.fetch(measure, []).map { |step| step.ends.size }
            sizes.empty? ? 0.0 : sizes.sum.fdiv(sizes.size)
          }
        end

        T::Sig::WithoutRuntime.sig { returns(T::Hash[Songs::Measure, T::Array[Guitar::Step]]) }
        def steps
          @steps ||= T.let(
            @tab.steps.group_by { |step| @tab.measure_at(step.tick) },
            T.nilable(T::Hash[Songs::Measure, T::Array[Guitar::Step]])
          )
        end
      end
    end
  end
end
