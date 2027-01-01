# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Finishing
      # Fingers a figure the same way each time it comes back, where that costs little. A hand
      # learns a shape once, so a pattern that stays put is easier than one that keeps changing.
      module Steady
        extend T::Sig

        # The most that a tab may get harder for it, as a share.
        WORTH = 1.05

        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(Tabs::Tab) }
        def self.of(tab)
          usual = usual_places(tab)
          return tab if usual.empty?

          steadier = tab.fingered(usual:)
          as_easy?(steadier, than: tab) ? steadier : tab
        end

        # Whether it is hardly harder, with no passage where the hand never rests, unless there was one before.
        T::Sig::WithoutRuntime.sig { params(steadier: Tabs::Tab, than: Tabs::Tab).returns(T::Boolean) }
        def self.as_easy?(steadier, than:)
          return false if Simplifying::Settling.needed?(steadier) && !Simplifying::Settling.needed?(than)

          steadier.grade.strain <= WORTH * than.grade.strain
        end

        # Tick => [[string, fret], ...], wherever measures with the same notes are fingered in
        # different ways. Most of them decide.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T::Hash[Integer, T::Array[[Integer, Integer]]]) }
        def self.usual_places(tab)
          alike(tab).each_with_object({}) do |measures, usual|
            ways = measures.map { |steps| steps.map { |step| places(step) } }
            next if ways.uniq.size < 2

            common = T.must(ways.tally.max_by(&:last)).first
            measures.each { |steps| usual.merge!(steps.map(&:tick).zip(common).to_h) }
          end
        end

        # The steps of each measure, grouped with those of other measures that have the same notes.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T::Array[T::Array[T::Array[Guitar::Step]]]) }
        def self.alike(tab)
          measures = tab.steps.group_by { |step| tab.measure_at(step.tick) }
          figures = measures.group_by { |measure, steps|
            steps.map { |step| [step.tick - measure.start, step.shape.pitches.sort] }
          }
          figures.values.map { |same| same.map(&:last) }
        end

        T::Sig::WithoutRuntime.sig { params(step: Guitar::Step).returns(T::Array[[Integer, Integer]]) }
        def self.places(step) = step.shape.places.map { |_, string, fret| [string, fret] }.sort
      end
    end
  end
end
