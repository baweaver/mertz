# typed: strict
# frozen_string_literal: true

require "yaml"

module Mertz
  module Teaching
    # What a player needs to know to play a tab well: the techniques, with where they are and how
    # to practice them, and what to know about the music.
    module Insights
      extend T::Sig

      # How much of a piece needs a technique, in measures, before it is worth a word.
      LEAST_SHARE = 0.05
      LEAST_MEASURES = 2

      # How many techniques to name, and places for each.
      MOST = 6
      PLACES = 4

      ADVICE = T.let(
        YAML.load_file(File.join(DATA, "advice.yml")),
        T::Hash[String, T::Hash[String, String]]
      )

      # A technique that a tab needs. share is how many of its measures need it.
      class Technique < T::Struct
        extend T::Sig

        const :id, Symbol
        const :share, Float
        const :places, T::Array[T::Range[Integer]]
        const :pattern, T.nilable(String)

        T::Sig::WithoutRuntime.sig { returns(String) }
        def name = advice.fetch("name")

        T::Sig::WithoutRuntime.sig { returns(String) }
        def why = advice.fetch("why")

        T::Sig::WithoutRuntime.sig { returns(String) }
        def practice = advice.fetch("practice")

        private

        T::Sig::WithoutRuntime.sig { returns(T::Hash[String, String]) }
        def advice = ADVICE.fetch(id.to_s)
      end

      class << self
        extend T::Sig

        # The ones that most of the piece needs first.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T::Array[Technique]) }
        def techniques(tab)
          finder = Techniques.new(tab)
          found = finder.call.filter_map do |id, ticks|
            numbers = ticks.map { |tick| tab.measure_at(tick).number }.uniq.sort
            share = numbers.size.fdiv(tab.measures.size)
            next if numbers.size < LEAST_MEASURES || share < LEAST_SHARE

            pattern = finder.pattern if %i[arpeggio tremolo].include?(id)
            Technique.new(id:, share:, places: runs(numbers).first(PLACES), pattern:)
          end

          found.sort_by { |one| -one.share }.first(MOST)
        end

        # What to know about the music itself, in sentences.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T::Array[String]) }
        def ideas(tab)
          [form(tab), high_point(tab), tuning(tab), tempos(tab)].compact
        end

        # What to learn first, in order. practice is what to call the exercises for the hardest measures.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, practice: String).returns(T::Array[String]) }
        def plan(tab, practice: "The practice sheet")
          hardest = Practice.new(tab).hardest.map(&:number)
          first = techniques(tab).first
          [
            ("Play the plucking on open strings first: #{first.pattern}." if first&.pattern),
            "Start with the hardest measures, #{listed(hardest.sort)}, while you're fresh. #{practice} takes them apart.",
            "Then learn it in phrases at 60% of the speed, and go on to the next one when three times in a row are clean.",
            "Last, play it through once a day without stopping, and mark where you stumble."
          ].compact
        end

        # Numbers in a row as ranges, the longest first.
        T::Sig::WithoutRuntime.sig { params(numbers: T::Array[Integer]).returns(T::Array[T::Range[Integer]]) }
        def runs(numbers)
          found = numbers.slice_when { |one, other| other > one + 1 }.map { |run| run.first..run.last }
          found.sort_by { |run| [-run.size, run.begin] }
        end

        private

        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T.nilable(String)) }
        def form(tab)
          form = Form.new(tab)
          one = form.returns.first or return
          share = (100 * (1 - form.new_share)).round
          "Measures #{range(one.first)} come back at #{one.again.begin}, so you learn them once. " \
            "#{share}% of the piece is something you have played already."
        end

        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T.nilable(String)) }
        def high_point(tab)
          measures = Arranging::Simplifying::Climax.new(tab).measures or return
          "The high point is measures #{range(measures)}. Save your loudest and fullest sound for it."
        end

        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T.nilable(String)) }
        def tuning(tab)
          return if tab.result.tuning == "standard"

          "Tune the strings to #{tab.string_names.join(" ")} first, low to high, and check them again after a few minutes."
        end

        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T.nilable(String)) }
        def tempos(tab)
          marks = tab.tempo_marks.drop(1)
          return if marks.empty?

          measures = marks.map { |tick, _| tab.measure_at(tick.round).number }.uniq
          "The tempo changes at #{measures.one? ? "measure" : "measures"} #{listed(measures.first(PLACES))}. Practice going from one to the other."
        end

        T::Sig::WithoutRuntime.sig { params(numbers: T::Range[Integer]).returns(String) }
        def range(numbers) = numbers.minmax.uniq.join("–")

        T::Sig::WithoutRuntime.sig { params(numbers: T::Array[Integer]).returns(String) }
        def listed(numbers)
          *others, last = numbers
          others.empty? ? last.to_s : "#{others.join(", ")} and #{last}"
        end
      end
    end
  end
end

require_relative "insights/techniques"
require_relative "insights/form"
