# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Simplifying
      # What was worked out already about versions of one tab: how to play them, and how hard they are.
      # A search comes back to the same notes again and again, and this is most of its work.
      class Notebook
        extend T::Sig

        sig { params(tab: Tabs::Tab).void }
        def initialize(tab)
          @tab = tab
          @fingered = T.let({}, T::Hash[[T::Array[Span], T::Hash[Integer, Integer]], Tabs::Tab])
          @strains = T.let({}, T::Hash[T::Array[T.untyped], Float])
        end

        # A tab with only these notes. lead is the tune, tick => pitch, and shed how many notes are gone. The same notes always
        # give the same tab.
        sig { params(spans: T::Array[Span], lead: T::Hash[Integer, Integer], shed: Integer).returns(Tabs::Tab) }
        def fingered(spans, lead:, shed:)
          @fingered[[spans, lead]] ||= converter(spans).tab(
            tuning: @tab.result.tuning,
            constraints: Guitar::Constraints.new(held: lead.to_set, tune: lead.to_set),
            markings: marked(lead),
            shed:
          )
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
