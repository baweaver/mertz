# typed: strict
# frozen_string_literal: true

module Mertz
  module Grading
    # Where a tab suddenly gets much harder than the rest of it.
    class Spikes < T::Struct
      extend T::Sig

      # How many measures in a row to look at, and how far above the usual they have to be: so
      # many times, and by so many levels.
      WINDOW = 3
      TIMES = 2.0
      LEVELS = 3.0

      # How many places to name.
      SHOWN = 3

      # The hardest first, such as [45..48, 9..12].
      const :places, T::Array[T::Range[Integer]]

      # The difficulty of the typical few measures, and of the hardest ones.
      const :usual, Float
      const :hardest, Float

      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(Spikes) }
      def self.of(tab)
        found = windows(tab)
        strains = found.map(&:last).sort
        usual = T.must(strains[strains.size / 2])
        high = found.select { |_, strain| strain >= [TIMES * usual, usual + LEVELS].max }
        numbers = high.flat_map(&:first).uniq.sort
        runs = numbers.slice_when { |one, following| following > one + 1 }
        places = runs.map { |run| run.first..run.last }.sort_by { |run|
          -T.must(high.filter_map { |inside, strain| strain if run.cover?(inside.first) }.max)
        }
        new(places:, usual:, hardest: T.must(strains.last))
      end

      # The numbers of every few measures in a row, and how hard they are.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T::Array[[T::Array[Integer], Float]]) }
      def self.windows(tab)
        steps = tab.steps.group_by { |step| tab.measure_at(step.tick) }
        tab.measures.each_cons([WINDOW, tab.measures.size].min).filter_map do |measures|
          inside = measures.flat_map { |measure| steps.fetch(measure, []) }
          [measures.map(&:number), tab.grade_of(inside).strain] if inside.any?
        end
      end

      # Such as "Jumps from difficulty 3 to 8 at measures 45-48.", or nil if it never does.
      T::Sig::WithoutRuntime.sig { returns(T.nilable(String)) }
      def to_s_or_nil
        return if places.empty?

        shown = places.first(SHOWN).map { |numbers| numbers.minmax.uniq.join("-") }
        others = places.size - shown.size
        more = " and #{others} more #{others == 1 ? "place" : "places"}" if others.positive?
        "Jumps from difficulty #{usual.round} to #{hardest.round} at measures " \
          "#{shown.join(", ")}#{more}."
      end
    end
  end
end
