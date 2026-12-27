# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Simplifying
      # Brings a tab under a ceiling by leaving notes out, the least missed first. It only
      # touches the measures that are too hard, so the rest stay as full as they were.
      class Simplifier
        extend T::Sig

        # A passage that is this many times too hard skips a step.
        FAR_OVER = 1.5

        # The share of the passages to ease when only the whole is too hard.
        HARDEST_SHARE = 0.34

        # Passages that use less than this share of what they may get notes back, and how often
        # to try.
        SPARE = 0.7
        REFILLS = 3

        # How often to look for jumps again, since a new fingering has new ones.
        LOOKS = 4

        # Slower tempos to suggest when notes alone don't get there, from the fastest.
        SLOWER = T.let([0.9, 0.8, 0.7, 0.6, 0.5].freeze, T::Array[Float])

        # ceiling is on the scale of Grade#level, from 1 to 10. highlights are the numbers of
        # measures that may be harder. With keep_height the tune stays in the octave it is in, for
        # when it was put there on purpose.
        sig do
          params(tab: Tabs::Tab, ceiling: Numeric, highlights: T::Array[T::Range[Integer]], keep_height: T::Boolean)
            .void
        end
        def initialize(tab, ceiling:, highlights: [], keep_height: false)
          @tab = tab
          @allowance = T.let(Allowance.new(tab, ceiling:, highlights:), Allowance)
          @shedding = T.let(Shedding.new(tab, allowance: @allowance, keep_height:), Shedding)
          @ceiling = T.let(ceiling.to_f, Float)
        end

        # The first version under the ceiling, or the easiest there is.
        sig { returns(Tabs::Tab) }
        def call
          @shedding.restore
          return @tab if @shedding.airy? && @allowance.landings(@tab).empty? && @allowance.under?(@tab)

          best = shed(down: 0)
          return best if @allowance.under?(best) || !@shedding.room_below?

          lower = shed(down: OCTAVE)
          strain(lower) < strain(best) ? lower : best
        end

        # Whether the whole and every passage are easy enough.
        sig { params(tab: Tabs::Tab).returns(T::Boolean) }
        def under?(tab) = @allowance.under?(tab)

        # How hard a tab is, apart from the passages that may be harder.
        sig { params(tab: Tabs::Tab).returns(Float) }
        def strain(tab) = @allowance.strain(tab)

        # The numbers of the measures that are still too hard.
        sig { params(tab: Tabs::Tab).returns(T::Array[Integer]) }
        def stubborn(tab) = @allowance.too_hard(tab).map(&:number)

        # Whether a phrase goes higher than the ceiling allows, and could come down.
        sig { returns(T::Boolean) }
        def high? = @shedding.high?

        # The share of its tempo at which a tab would be easy enough, if there is one.
        sig { params(tab: Tabs::Tab).returns(T.nilable(Float)) }
        def tempo_for(tab)
          SLOWER.find do |share|
            slow = tab.clock.tempos.map { |tick, bpm| [tick, bpm * share] }
            @allowance.under?(tab, clock: Songs::Clock.new(slow))
          end
        end

        private

        # Sheds a step at a time until the tab is easy enough or there is nothing left to shed.
        sig { params(down: Integer).returns(Tabs::Tab) }
        def shed(down:)
          @shedding.restore
          best = T.let(nil, T.nilable(Tabs::Tab))
          loop do
            tab = lighten(solve(down:), down:)
            best = tab if best.nil? || strain(tab) < strain(best)
            return refill(give_back(tab, down:), down:) if @allowance.under?(tab)
            return relieved(best, last: tab, down:) unless ease(tab)
          end
        end

        # Takes weight off the chords that the hand has to jump to, until none is too heavy.
        sig { params(tab: Tabs::Tab, down: Integer).returns(Tabs::Tab) }
        def lighten(tab, down:)
          LOOKS.times do
            found = @allowance.landings(tab).reject { |tick| @shedding.landings.include?(tick) }
            break if found.empty?

            @shedding.landings.merge(found)
            tab = solve(down:)
          end

          tab
        end

        # Where nothing helped, the bass comes back: a passage that stays hard may as well sound
        # like something.
        sig { params(best: Tabs::Tab, last: Tabs::Tab, down: Integer).returns(Tabs::Tab) }
        def relieved(best, last:, down:)
          @allowance.too_hard(last).each { |measure|
            @shedding.levels[measure] = [@shedding.level_of(measure), Shedding::INNER].min
          }
          fuller = solve(down:)
          worth_it = strain(fuller) <= [@ceiling, strain(best)].max
          worth_it ? fuller : best
        end

        # Undoes a step everywhere, for as long as the tab stays easy enough.
        sig { params(tab: Tabs::Tab, down: Integer).returns(Tabs::Tab) }
        def give_back(tab, down:)
          while @shedding.levels.any?
            before = @shedding.levels.dup
            @shedding.levels.transform_values! { |level| level - 1 }
            @shedding.levels.reject! { |_, level| level.zero? }
            fuller = lighten(solve(down:), down:)
            if !@allowance.under?(fuller)
              @shedding.levels.replace(before)
              break
            end

            tab = fuller
          end

          tab
        end

        # Undoes a step where a passage is easier than it has to be, so that thinning one place
        # doesn't leave its neighbors bare.
        sig { params(tab: Tabs::Tab, down: Integer).returns(Tabs::Tab) }
        def refill(tab, down:)
          REFILLS.times do
            before = @shedding.levels.dup
            bare = @allowance.passages(tab).select { |_, load| load < SPARE }.flat_map(&:first).uniq
            bare &= @shedding.levels.keys
            break if bare.empty?

            bare.each { |measure| @shedding.levels[measure] = @shedding.level_of(measure) - 1 }
            @shedding.levels.reject! { |_, level| level.zero? }
            fuller = lighten(solve(down:), down:)
            if !@allowance.under?(fuller)
              @shedding.levels.replace(before)
              break
            end

            tab = fuller
          end

          tab
        end

        # Moves the hardest measures on by a step. False if they have all been through.
        sig { params(tab: Tabs::Tab).returns(T::Boolean) }
        def ease(tab)
          found = @allowance.passages(tab)
          over = found.select { |_, load| load > 1 }
          over = hardest(found) if over.empty?
          steps = Hash.new(0)
          over.each do |measures, load|
            step = load > FAR_OVER ? 2 : 1
            measures.each { |measure| steps[measure] = [steps[measure], step].max }
          end

          steps.reject! { |measure, _| @shedding.level_of(measure) >= Shedding::LAST }
          steps.each { |measure, step|
            @shedding.levels[measure] = [@shedding.level_of(measure) + step, Shedding::LAST].min
          }
          steps.any?
        end

        # The passages to work on when it is only the whole that is too hard.
        sig do
          params(found: T::Array[[T::Array[Songs::Measure], Float]])
            .returns(T::Array[[T::Array[Songs::Measure], Float]])
        end
        def hardest(found)
          open = found.select { |measures, _|
            measures.any? { |measure|
              @shedding.level_of(measure) < Shedding::LAST && !@allowance.highlight_at(measure)
            }
          }
          open.max_by((HARDEST_SHARE * found.size).ceil) { |_, load| load }
        end

        # Fingers what is left.
        sig { params(down: Integer).returns(Tabs::Tab) }
        def solve(down:)
          kept = @shedding.call(down:)
          spans = kept.map { |note| [note.start, note.stop, note.pitch] }
          spans = spans.uniq { |start, _, pitch| [start, pitch] }.sort
          lead = kept.select { |note| note.role == :tune }.to_h { |note| [note.start, note.pitch] }
          converter(spans).tab(
            tuning: @tab.result.tuning,
            constraints: Guitar::Constraints.new(held: lead.to_set, tune: lead.to_set),
            markings: marked(lead),
            shed: @shedding.total - spans.size
          )
        end

        # The markings of the tab, with what is left of the tune.
        sig { params(lead: T::Hash[Integer, Integer]).returns(Tabs::Markings) }
        def marked(lead)
          before = @tab.markings
          Tabs::Markings.new(
            lead: before.lead.empty? ? {} : lead,
            cues: before.cues,
            lines: before.lines,
            harmonics: before.harmonics
          )
        end

        sig { params(spans: T::Array[Span]).returns(Converter) }
        def converter(spans)
          opening = T.must(@tab.measures.first)
          Converter.new(
            @tab.song(spans),
            title: @tab.title,
            capo: @tab.result.capo,
            hand: Guitar::Hand.yardstick,
            pickup: opening.number.zero? ? opening.length.fdiv(BEAT) : 0,
            octaves: false
          )
        end
      end
    end
  end
end
