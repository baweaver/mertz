# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Simplifying
      # How hard each part of a tab may be, and how hard it is. The passages that matter most may be
      # harder than the rest.
      class Allowance
        extend T::Sig

        # How much harder than the whole piece a passage may be. In pieces that exam boards
        # grade, the hardest three measures are often more than twice as hard as the rest.
        PASSAGE = 2.5
        EASIEST_PASSAGE = 5.0
        PASSAGE_MEASURES = 3

        # The same for a single measure. A short burst may be harder than a passage.
        BURST = 5.0
        EASIEST_BURST = 10.0

        # A tab is under a ceiling if it would be rounded to it.
        HALF_LEVEL = 0.5

        # How many levels harder the passages that matter most may be.
        STRETCH = 3

        # From this ceiling on, a phrase may go as high as Height allows. Below it, the limit is
        # for a beginner.
        FREE = 3
        FRETS_PER_LEVEL = 2
        FIRST_FRETS = 1

        # How many fingers may land together after a jump, up to each ceiling.
        LANDING = T.let({2.0 => 1, 4.0 => 2, 7.0 => 3, 10.0 => 4}.freeze, T::Hash[Float, Integer])

        # A jump goes at least this many frets, in less than this many seconds.
        JUMP = 2
        TIME_TO_LAND = 1.0

        # ceiling is on the scale of Grade#level, from 1 to 10. highlights are the numbers of
        # measures that may be harder.
        T::Sig::WithoutRuntime.sig do
          params(tab: Tabs::Tab, ceiling: Numeric, highlights: T::Array[T::Range[Integer]], notebook: Notebook).void
        end
        def initialize(tab, ceiling:, highlights:, notebook: Notebook.new(tab))
          @notebook = notebook
          @measures = T.let(tab.measures, T::Array[Songs::Measure])
          @ceiling = T.let(ceiling.to_f, Float)
          @highlights = highlights
        end

        # Whether the whole and every passage are easy enough.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, clock: Songs::Clock).returns(T::Boolean) }
        def under?(tab, clock: tab.clock)
          strain(tab, clock:) < @ceiling + HALF_LEVEL && passages(tab, clock:).none? { |_, load| load > 1 }
        end

        # How hard a tab is, apart from the passages that may be harder.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, clock: Songs::Clock).returns(Float) }
        def strain(tab, clock: tab.clock)
          rest = tab.steps.reject { |step| highlight_at(measure_of(step.tick)) }
          rest.empty? ? 0.0 : @notebook.strain(rest, clock:)
        end

        # The measures of every passage that is too hard.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T::Array[Songs::Measure]) }
        def too_hard(tab) = passages(tab).select { |_, load| load > 1 }.flat_map(&:first).uniq

        # Every few measures in a row, with how hard they are as a share of how hard they may
        # be. A highlight is one more of those, and has to fit its own ceiling as a whole.
        T::Sig::WithoutRuntime.sig {
          params(tab: Tabs::Tab, clock: Songs::Clock).returns(T::Array[[T::Array[Songs::Measure], Float]])
        }
        def passages(tab, clock: tab.clock)
          steps = tab.steps.group_by { |step| measure_of(step.tick) }
          size = [PASSAGE_MEASURES, @measures.size].min
          marked = @highlights.map { |numbers|
            @measures.select { |measure| numbers.cover?(measure.number) }
          }
          [
            *marked.map { |measures| [measures, stretched] },
            *@measures.each_cons(size).map { |measures| [measures, allowed(measures)] },
            *@measures.map { |measure| [[measure], allowed_burst(measure)] }
          ].filter_map do |measures, most|
            inside = measures.flat_map { |measure| steps.fetch(measure, []) }
            [measures, @notebook.strain(inside, clock:) / most] if inside.any?
          end
        end

        # Where too many fingers land together after a jump. An open string on the way gives
        # the hand time to move.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T::Array[Integer]) }
        def landings(tab)
          hand = T.let(nil, T.nilable(Integer))
          before = T.let(nil, T.nilable(Guitar::Step))
          tab
            .steps
            .select do |step|
              from = hand
              hand, = Guitar::Hand.yardstick.move(hand, shape: step.shape)
              frets = from && hand ? (hand - from).abs : 0
              heavy = heavy?(step, after: before, frets:, clock: tab.clock)
              before = step
              heavy
            end
            .map(&:tick)
        end

        # Where the hand has no time to get to.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T::Array[Integer]) }
        def rushed(tab) = Guitar::Haste.of(tab)

        # What a table allows under the ceiling of a measure.
        T::Sig::WithoutRuntime.sig { params(table: T::Hash[Float, Integer], measure: Songs::Measure).returns(Integer) }
        def up_to(table, measure:)
          ceiling = ceiling_of(measure)
          T.must(table.find { |most, _| ceiling <= most }).last
        end

        # The highlight that a measure is part of.
        T::Sig::WithoutRuntime.sig { params(measure: Songs::Measure).returns(T.nilable(T::Range[Integer])) }
        def highlight_at(measure) = @highlights.find { |numbers| numbers.cover?(measure.number) }

        # The measure that a tick is in.
        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(Songs::Measure) }
        def measure_of(tick)
          T.must(@measures.bsearch { |measure| measure.stop > tick } || @measures.last)
        end

        # The highest fret that a phrase may go to.
        T::Sig::WithoutRuntime.sig { params(phrase: T::Array[Songs::Measure]).returns(Integer) }
        def highest_fret(phrase)
          ceiling = T.must(phrase.map { |measure| ceiling_of(measure) }.max)
          ceiling < FREE ? (FRETS_PER_LEVEL * ceiling + FIRST_FRETS).round : Height::FREE_FRETS
        end

        private

        T::Sig::WithoutRuntime.sig { params(measure: Songs::Measure).returns(Float) }
        def ceiling_of(measure) = highlight_at(measure) ? stretched : @ceiling

        T::Sig::WithoutRuntime.sig { returns(Float) }
        def stretched = [@ceiling + STRETCH, Grading::Grade::LEVELS.end.to_f].min

        T::Sig::WithoutRuntime.sig { params(measures: T::Array[Songs::Measure]).returns(Float) }
        def allowed(measures)
          ceiling = T.must(measures.map { |measure| ceiling_of(measure) }.max)
          Grading::Grade.bent([PASSAGE * ceiling, EASIEST_PASSAGE].max)
        end

        T::Sig::WithoutRuntime.sig { params(measure: Songs::Measure).returns(Float) }
        def allowed_burst(measure) = Grading::Grade.bent([BURST * ceiling_of(measure), EASIEST_BURST].max)

        T::Sig::WithoutRuntime.sig {
          params(step: Guitar::Step, after: T.nilable(Guitar::Step), frets: Integer, clock: Songs::Clock).returns(
            T::Boolean
          )
        }
        def heavy?(step, after:, frets:, clock:)
          return false if frets < JUMP || after.nil? || after.shape.hand.nil?

          most = up_to(LANDING, measure: measure_of(step.tick))
          time = clock.seconds_at(step.tick) - clock.seconds_at(after.tick)
          step.shape.fingers.values.uniq.size > most && time < TIME_TO_LAND
        end
      end
    end
  end
end
