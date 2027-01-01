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

        # How often to look for moves that the hand has no time for.
        CALMING = 8

        # Slower tempos to suggest when notes alone don't get there, from the fastest.
        SLOWER = T.let([0.9, 0.8, 0.7, 0.6, 0.5].freeze, T::Array[Float])

        # ceiling is on the scale of Grade#level, from 1 to 10. highlights are the numbers of
        # measures that may be harder. With keep_height the tune stays in the octave it is in, for
        # when it was put there on purpose. way is how the
        # whole piece has less in it. notebook is for whoever simplifies the same tab again.
        T::Sig::WithoutRuntime.sig do
          params(
            tab: Tabs::Tab,
            ceiling: Numeric,
            highlights: T::Array[T::Range[Integer]],
            keep_height: T::Boolean,
            way: Way,
            notebook: Notebook
          )
            .void
        end
        def initialize(
          tab,
          ceiling:,
          highlights: [],
          keep_height: false,
          way: Way.new,
          notebook: Notebook.new(tab)
        )
          @tab = tab
          @notebook = notebook
          @allowance = T.let(Allowance.new(tab, ceiling:, highlights:, notebook:), Allowance)
          @shedding = T.let(Shedding.new(tab, allowance: @allowance, keep_height:, way:), Shedding)
          @ceiling = T.let(ceiling.to_f, Float)
        end

        # The first version under the ceiling, or the easiest there is.
        T::Sig::WithoutRuntime.sig { returns(Tabs::Tab) }
        def call
          @shedding.restore
          return settled(@tab) if fine?(@tab)

          best = settled(even(shed(down: 0), down: 0))
          return best if @allowance.under?(best) || !@shedding.room_below?

          lower = settled(even(shed(down: OCTAVE), down: OCTAVE))
          strain(lower) < strain(best) ? lower : best
        end

        # The whole tab but for the grips that there is no time for at its speed.
        T::Sig::WithoutRuntime.sig { returns(Tabs::Tab) }
        def implied = @shedding.dense? ? fingered(@shedding.sparse) : @tab

        # Whether the whole and every passage are easy enough.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T::Boolean) }
        def under?(tab) = @allowance.under?(tab)

        # How hard a tab is, apart from the passages that may be harder.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(Float) }
        def strain(tab) = @allowance.strain(tab)

        # Whether a phrase goes higher than the ceiling allows, and could come down.
        T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
        def high? = @shedding.high?

        # The share of its tempo at which a tab would be easy enough, if there is one.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T.nilable(Float)) }
        def tempo_for(tab)
          SLOWER.find do |share|
            slow = tab.clock.tempos.map { |tick, bpm| [tick, bpm * share] }
            @allowance.under?(tab, clock: Songs::Clock.new(slow))
          end
        end

        private

        # Sheds a step at a time until the tab is easy enough or there is nothing left to shed.
        T::Sig::WithoutRuntime.sig { params(down: Integer).returns(Tabs::Tab) }
        def shed(down:)
          @shedding.restore
          best = T.let(nil, T.nilable(Tabs::Tab))
          loop do
            tab = lighten(solve(down:), down:)
            best = tab if best.nil? || strain(tab) < strain(best)
            return calm(refill(give_back(tab, down:), down:), down:) if @allowance.under?(tab)
            return calm(relieved(best, last: tab, down:), down:) unless ease(tab)
          end
        end

        # Whether there is nothing to do.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T::Boolean) }
        def fine?(tab)
          @shedding.airy? && @allowance.under?(tab) && @allowance.landings(tab).empty? && @allowance.rushed(tab).empty?
        end

        # Leaves out what the hand has no time to get to, however easy the rest is. A new fingering may have other
        # such moves, so it looks again.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, down: Integer).returns(Tabs::Tab) }
        def calm(tab, down:)
          CALMING.times do
            found = @allowance.rushed(tab)
            break if found.empty? || !@shedding.calm(found)

            tab = solve(down:)
          end

          tab
        end

        # Without what is left of figures that mostly went, so that nothing limps.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, down: Integer).returns(Tabs::Tab) }
        def even(tab, down:) = @shedding.even(tab.steps.to_set(&:tick)) ? solve(down:) : tab

        # With no more new grips in a row than a hand can take. It goes by the fingering, so nothing may be solved after it.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(Tabs::Tab) }
        def settled(tab) = Settling.new(tab, notebook: @notebook).call

        # Takes weight off the chords that the hand has to jump to, until none is too heavy.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, down: Integer).returns(Tabs::Tab) }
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
        T::Sig::WithoutRuntime.sig { params(best: Tabs::Tab, last: Tabs::Tab, down: Integer).returns(Tabs::Tab) }
        def relieved(best, last:, down:)
          @allowance.too_hard(last).each { |measure|
            @shedding.levels[measure] = [@shedding.level_of(measure), Shedding::INNER].min
          }
          fuller = solve(down:)
          worth_it = strain(fuller) <= [@ceiling, strain(best)].max
          worth_it ? fuller : best
        end

        # Undoes a step everywhere, for as long as the tab stays easy enough.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, down: Integer).returns(Tabs::Tab) }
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
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, down: Integer).returns(Tabs::Tab) }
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
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T::Boolean) }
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
          busy = steps.reject { |measure, _| rests?(measure) }
          steps = busy if busy.any?
          steps.each { |measure, step|
            @shedding.levels[measure] = [@shedding.level_of(measure) + step, Shedding::LAST].min
          }
          steps.any?
        end

        # Whether a measure hardly moves and is down to its tune and bass. It isn't what makes the passage hard,
        # and without its bass the music would stop.
        T::Sig::WithoutRuntime.sig { params(measure: Songs::Measure).returns(T::Boolean) }
        def rests?(measure) = @shedding.level_of(measure) >= Shedding::INNER && @shedding.still?(measure)

        # The passages to work on when it is only the whole that is too hard.
        T::Sig::WithoutRuntime.sig do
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
        T::Sig::WithoutRuntime.sig { params(down: Integer).returns(Tabs::Tab) }
        def solve(down:) = fingered(@shedding.call(down:))

        T::Sig::WithoutRuntime.sig { params(kept: T::Array[Shedding::Part]).returns(Tabs::Tab) }
        def fingered(kept)
          spans = kept.map { |note| [note.start, note.stop, note.pitch] }
          spans = spans.uniq { |start, _, pitch| [start, pitch] }.sort
          lead = kept.select { |note| note.role == :tune }.to_h { |note| [note.start, note.pitch] }
          @notebook.fingered(spans, lead:, shed: @shedding.total - spans.size)
        end
      end
    end
  end
end
