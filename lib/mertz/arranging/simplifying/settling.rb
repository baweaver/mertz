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

        # Half a step apart, in any octave.
        RUBBING = T.let([1, OCTAVE - 1].freeze, T::Array[Integer])

        # Whether a tab with a tune is too much for the hand somewhere.
        sig { params(tab: Tabs::Tab).returns(T::Boolean) }
        def self.needed?(tab)
          tab.markings.lead.any? && Guitar::Grips.new(tab.steps, clock: tab.clock).over.any?
        end

        sig { params(tab: Tabs::Tab, notebook: Notebook).void }
        def initialize(tab, notebook:)
          @tab = tab
          @notebook = notebook
          @lead = T.let(tab.markings.lead, T::Hash[Integer, Integer])
          @busy = T.let([], T::Array[Integer])
          @calm = T.let({}, T::Hash[Integer, Float])
        end

        # The first version that isn't too much for the hand, and no harder in other ways than it was. If there is none, it
        # is the one with the least trouble, which may be the tab as it came.
        sig { returns(Tabs::Tab) }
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

        private

        # A hand that moves less often has to stretch, or to go further when it does.
        sig { params(tab: Tabs::Tab).returns(Float) }
        def strain(tab) = @notebook.strain(tab.steps, clock: tab.clock)

        # How many moves come too soon.
        sig { params(tab: Tabs::Tab).returns(Integer) }
        def rushed(tab) = Guitar::Haste.in(tab.steps, clock: tab.clock).size

        # What the hand can't do: the passages with too many new grips, and the moves that come too soon, of which there were
        # so many before.
        sig { params(tab: Tabs::Tab, hurried: Integer).returns(Integer) }
        def trouble(tab, hurried:) = passages(tab).size + [rushed(tab), hurried].max

        # Where there are too many new grips in a row.
        sig { params(tab: Tabs::Tab).returns(T::Array[Guitar::Grips::Passage]) }
        def passages(tab) = Guitar::Grips.new(tab.steps, clock: tab.clock).over

        sig { params(what: Symbol, price: Float).void }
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

        sig { params(tab: Tabs::Tab, soft: T::Hash[Strike, Integer]).returns(Tabs::Tab) }
        def fingered(tab, soft: {})
          gone = @tab.spans.size - tab.spans.size
          @notebook.fingered(tab.spans, lead: @lead, shed: @tab.shed + gone, calm: @calm.dup, soft:)
        end

        # The notes of a chord that may go, with what each costs.
        sig { params(step: Guitar::Step, what: Symbol).returns(T::Hash[Strike, Integer]) }
        def spare(step, what:)
          return {} if what == :nothing || step.shape.frets.size < 2

          loose = (step.ends.keys - staying(step)).to_h { |pitch| [[step.tick, pitch], worth(pitch, step:)] }
          loose.select { |_, worth| worth <= WORTH.fetch(what) }
        end

        # What it costs to leave a note out.
        sig { params(pitch: Integer, step: Guitar::Step).returns(Integer) }
        def worth(pitch, step:)
          pitches = step.ends.keys
          return WORTH.fetch(:bass) if pitch < Shedding::BASS_BELOW && pitch == pitches.min

          doubled = pitches.any? { |other| other != pitch && ((other - pitch) % OCTAVE).zero? }
          WORTH.fetch(doubled ? :doubled : :inner)
        end

        # The tune and the first bass of a measure, or the top of a chord without them, and what rubs against them.
        sig { params(step: Guitar::Step).returns(T::Array[Integer]) }
        def staying(step)
          pitches = step.ends.keys
          low = T.must(pitches.min)
          first = @tab.measure_at(step.tick).start == step.tick
          sung = @lead[step.tick]
          outer = [sung, (low if first)].compact
          outer << T.must(pitches.max) if outer.empty?
          outer | pitches.select { |pitch| [low, sung].compact.any? { |other| rubs?(pitch, other) } }
        end

        sig { params(pitch: Integer, other: Integer).returns(T::Boolean) }
        def rubs?(pitch, other) = RUBBING.include?((pitch - other) % OCTAVE)
      end
    end
  end
end
