# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Simplifying
      # Gives the left hand a rest where it has to take too many new grips in a row.
      #
      # First it looks for another way to play the same notes, with a hand that stays. If there is none, chords lose
      # what they have twice, and then other notes between the tune and the bass, so that the figure breaks a chord that
      # was struck. A bass after the first beat is the last to go. The tune stays, the bass that a measure begins with,
      # everything that rubs against either, and something at every moment, for the rhythm. A chord that lies in the grip
      # only loses a note if that lets the hand stay longer. It only touches music with a tune that is known. In the rest
      # nobody can tell what may go.
      class Settling
        extend T::Sig

        # What may go at each step, and what a new grip costs the solver there. To leave the position costs it 6, and to
        # have too little time for a move 12, so the first price only decides between two ways that are as good.
        STEPS = T.let(
          [
            [:nothing, 8.0],
            [:nothing, 20.0],
            [:doubled, 12.0],
            [:doubled, 24.0],
            [:inner, 12.0],
            [:inner, 24.0],
            [:inner, 48.0],
            [:bass, 24.0],
            [:bass, 48.0]
          ].freeze,
          T::Array[[Symbol, Float]]
        )

        # What it costs to leave a note out. At each step those that cost no more than that may go.
        WORTH = T.let({doubled: 4, inner: 9, bass: 20}.freeze, T::Hash[Symbol, Integer])

        # The same where the hand has no time to get to. A move that comes too soon costs the solver 12, so it leaves a
        # note out if that is enough to get there in time, and never for nothing.
        WORTH_IN_HASTE = T.let({doubled: 3, inner: 6, bass: 10}.freeze, T::Hash[Symbol, Integer])

        # How often to look again, since a new fingering may have other such moves.
        LOOKS = 4

        # Half a step apart, in any octave.
        RUBBING = T.let([1, OCTAVE - 1].freeze, T::Array[Integer])

        # Whether a tab with a tune is too much for the hand somewhere.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T::Boolean) }
        def self.needed?(tab)
          tab.markings.lead.any? && Guitar::Grips.new(tab.steps, clock: tab.clock).over.any?
        end

        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, notebook: Notebook).void }
        def initialize(tab, notebook:)
          @tab = tab
          @notebook = notebook
          @lead = T.let(tab.markings.lead, T::Hash[Integer, Integer])
          @busy = T.let([], T::Array[Integer])
          @calm = T.let({}, T::Hash[Integer, Float])
        end

        # The first version that isn't too much for the hand, and no harder in other ways than it was. If there is none, it
        # is the one with the least trouble, which may be the tab as it came.
        T::Sig::WithoutRuntime.sig { returns(Tabs::Tab) }
        def call
          return @tab unless Settling.needed?(@tab)

          most, hurried = strain(@tab), rushed(@tab)
          tried = [@tab]
          STEPS.each do |what, price|
            break if what == :bass && tried.any? { |tab| trouble(tab, hurried:) <= hurried }

            settle(what:, price:)
            return @tab if trouble(@tab, hurried:) <= hurried && strain(@tab) <= most

            tried << @tab
          end

          T.must(tried.min_by { |tab| [trouble(tab, hurried:), strain(tab)] })
        end

        # The tab without what a hand has no time to get to, as far as something that accompanies the tune can go for it.
        # Everywhere else it has the same notes. Another fingering may find the time, so that is asked first.
        T::Sig::WithoutRuntime.sig { returns(Tabs::Tab) }
        def unhurried
          late = @lead.empty? || rushed(@tab).zero? ? [] : late_in(@tab)
          LOOKS.times do
            break if late.empty?

            # Once more without prices, so that what went is counted.
            calmer = fingered(fingered(@tab, soft: in_haste(late)))
            still = late_in(calmer)
            break if still.size >= late.size || passages(calmer).size > passages(@tab).size

            @tab, late = calmer, still
          end

          @tab
        end

        private

        # A hand that moves less often has to stretch, or to go further when it does.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(Float) }
        def strain(tab) = @notebook.strain(tab.steps, clock: tab.clock)

        # How many moves come too soon.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(Integer) }
        def rushed(tab) = Guitar::Haste.of(tab).size

        # What the hand can't do: the passages with too many new grips, and the moves that come too soon, of which there were
        # so many before.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, hurried: Integer).returns(Integer) }
        def trouble(tab, hurried:) = passages(tab).size + [rushed(tab), hurried].max

        # Where there are too many new grips in a row.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T::Array[Guitar::Grips::Passage]) }
        def passages(tab) = Guitar::Grips.new(tab.steps, clock: tab.clock).over

        T::Sig::WithoutRuntime.sig { params(what: Symbol, price: Float).void }
        def settle(what:, price:)
          over = passages(@tab)
          @busy |= @tab.steps.map(&:tick).select { |tick|
            over.any? { |passage| tick.between?(passage.start, passage.stop) }
          }
          @calm = @busy.to_h { |tick| [tick, price] }
          busy = @tab.steps.select { |step| @calm.key?(step.tick) }
          soft = busy.map { |step| spare(step, what:) }.reduce({}, :merge)
          thinner = fingered(@tab, soft:)
          @tab = soft.empty? ? thinner : fingered(thinner)
        end

        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, soft: T::Hash[Strike, Integer]).returns(Tabs::Tab) }
        def fingered(tab, soft: {})
          gone = @tab.spans.size - tab.spans.size
          @notebook.fingered(tab.spans, lead: @lead, shed: @tab.shed + gone, calm: @calm.dup, soft:)
        end

        # Ticks of the moves that come too soon with the best fingering.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T::Array[Integer]) }
        def late_in(tab) = Guitar::Haste.of(Guitar::Fingering.of(tab))

        # What may go of the moments that come too soon, and of those right before them.
        T::Sig::WithoutRuntime.sig { params(late: T::Array[Integer]).returns(T::Hash[Strike, Integer]) }
        def in_haste(late)
          pairs = Common::Neighbors.in(@tab.steps).select { |_, step| late.include?(step.tick) }
          pairs
            .flatten
            .uniq
            .map { |step| passing(step) || spare(step, what: :bass, worth: WORTH_IN_HASTE) }
            .reduce({}, :merge)
        end

        # All that is struck off the beat where the tune isn't. The moment may go too.
        T::Sig::WithoutRuntime.sig { params(step: Guitar::Step).returns(T.nilable(T::Hash[Strike, Integer])) }
        def passing(step)
          return if @lead.key?(step.tick) || @tab.measure_at(step.tick).on_beat?(step.tick)

          step.ends.keys.to_h { |pitch| [[step.tick, pitch], WORTH_IN_HASTE.fetch(part(pitch, step:))] }
        end

        # The notes of a chord that may go, with what each costs.
        T::Sig::WithoutRuntime.sig {
          params(step: Guitar::Step, what: Symbol, worth: T::Hash[Symbol, Integer]).returns(T::Hash[Strike, Integer])
        }
        def spare(step, what:, worth: WORTH)
          return {} if what == :nothing || step.shape.frets.size < 2

          loose = (step.ends.keys - staying(step)).to_h { |pitch|
            [[step.tick, pitch], worth.fetch(part(pitch, step:))]
          }
          loose.select { |_, price| price <= worth.fetch(what) }
        end

        # What a note is in its chord.
        T::Sig::WithoutRuntime.sig { params(pitch: Integer, step: Guitar::Step).returns(Symbol) }
        def part(pitch, step:)
          pitches = step.ends.keys
          return :bass if pitch < Shedding::BASS_BELOW && pitch == pitches.min

          doubled = pitches.any? { |other| other != pitch && ((other - pitch) % OCTAVE).zero? }
          doubled ? :doubled : :inner
        end

        # The tune and the first bass of a measure, or the top of a chord without them, and what rubs against them.
        T::Sig::WithoutRuntime.sig { params(step: Guitar::Step).returns(T::Array[Integer]) }
        def staying(step)
          pitches = step.ends.keys
          low = T.must(pitches.min)
          first = @tab.measure_at(step.tick).start == step.tick
          sung = @lead[step.tick]
          outer = [sung, (low if first)].compact
          outer << T.must(pitches.max) if outer.empty?
          outer | pitches.select { |pitch| [low, sung].compact.any? { |other| rubs?(pitch, other) } }
        end

        T::Sig::WithoutRuntime.sig { params(pitch: Integer, other: Integer).returns(T::Boolean) }
        def rubs?(pitch, other) = RUBBING.include?((pitch - other) % OCTAVE)
      end
    end
  end
end
