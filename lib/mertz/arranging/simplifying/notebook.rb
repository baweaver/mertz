# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Simplifying
      # What was worked out already about versions of one tab: how to play them, and how hard they are.
      # A search comes back to the same notes again and again, and this is most of its work.
      class Notebook
        extend T::Sig

        # slurs is whether a quick step may be slurred, in music with a tune that is known.
        sig { params(tab: Tabs::Tab, slurs: T::Boolean).void }
        def initialize(tab, slurs: true)
          @tab = tab
          @slurs = T.let(slurs && tab.markings.lead.any?, T::Boolean)
          @fingered = T.let({}, T::Hash[T::Array[T.untyped], Tabs::Tab])
          @strains = T.let({}, T::Hash[T::Array[T.untyped], Float])
        end

        # A tab with only these notes. lead is the tune, tick => pitch, and shed how many notes are gone. The same notes always
        # give the same tab. calm is what new grips cost, and soft are notes that may go, as Constraints has them.
        sig {
          params(
            spans: T::Array[Span],
            lead: T::Hash[Integer, Integer],
            shed: Integer,
            calm: T::Hash[Integer, Float],
            soft: T::Hash[Strike, Integer]
          )
            .returns(Tabs::Tab)
        }
        def fingered(spans, lead:, shed:, calm: {}, soft: {})
          @fingered[[spans, lead, calm, soft]] ||= converter(spans)
            .tab(
              tuning: @tab.result.tuning,
              constraints: Guitar::Constraints.new(held: lead.to_set, tune: lead.to_set, calm:, soft:),
              markings: marked(lead),
              shed:
            )
            .then { |tab| @slurs || @tab.markings.lead.empty? ? tab.slurred : tab }
        end

        # How hard some moments in a row are. The same grips at the same times are as hard in any version.
        sig { params(steps: T::Array[Guitar::Step], clock: Songs::Clock).returns(Float) }
        def strain(steps, clock:)
          key = [clock.tempos, steps.map { |step| [step.tick, step.shape] }]
          @strains[key] ||= Grading::Grade.for(steps, clock:).strain
        end

        private

        # The markings of the tab, with what is left of the tune.
        sig { params(lead: T::Hash[Integer, Integer]).returns(Tabs::Markings) }
        def marked(lead)
          @tab.markings.but(lead: @tab.markings.lead.empty? ? {} : lead)
        end

        sig { params(spans: T::Array[Span]).returns(Converter) }
        def converter(spans)
          Converter.new(
            @tab.song(spans),
            title: @tab.title,
            capo: @tab.result.capo,
            hand: @slurs ? Guitar::Hand.slurring : Guitar::Hand.yardstick,
            octaves: false
          )
        end
      end
    end
  end
end
