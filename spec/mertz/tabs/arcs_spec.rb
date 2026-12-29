# typed: false
# frozen_string_literal: true

module Mertz
  module Tabs
    RSpec.describe Arcs do
      # A sixteenth each on the second string, with the second and the fourth slurred.
      let(:tab) {
        steps = [1, 3, 1, 0].each_with_index.map { |fret, index|
          place = [Guitar::OPEN_B + fret, 4, fret]
          shape = Guitar::Hand.yardstick.finger([place])
          Guitar::Step.new(tick: index * 12, ends: {place.first => index * 12 + 12}, shape:, cost: 0.0)
        }
        strikes = steps.values_at(1, 3).to_set { |step| [step.tick, step.ends.keys.first] }
        plain = tab_of([[0, 12, 60], [12, 24, 62], [24, 36, 60], [36, 48, 59]])
        T.unsafe(plain).send(:but, result: plain.result.fingered(steps), markings: Markings.new(slurs: strikes))
      }

      # A line of music in points, with these onsets by their ticks.
      def line(places)
        onsets = places.map { |tick, x| Page::Onset.new(tick:, length: 12, places: [], x:) }
        [[Page::Box.new(measure: tab.measures.first, onsets:, lead: 0.0, width: 100.0, rests: []), 0.0]]
      end

      def arcs_in(places) = described_class.new(tab).on(line(places), scale: 1.0, right: 100.0)

      it "draws a slur over the end of a line in both lines" do
        found = arcs_in({0 => 10.0, 12 => 20.0, 24 => 90.0}).map { |arc| [arc.from, arc.to, arc.string, arc.letter] }
        expect(found).to(eq([[11.0, 19.0, 4, "h"], [91.0, 100.0, 4, "p"]]))
        expect(arcs_in({36 => 70.0}).map(&:to)).to(eq([69.0]))
      end

      it "makes room above the strings only where something stands over an arc" do
        arcs = arcs_in({0 => 10.0, 12 => 20.0})
        expect(described_class.lift(arcs, over: [[15.0, 18.0]])).to(be > 3)
        expect(described_class.lift(arcs, over: [[30.0, 40.0]])).to(eq(0.0))
        low = arcs.map { |arc| arc.with(string: 2) }
        expect(described_class.lift(low, over: [[15.0, 18.0]])).to(eq(0.0))
      end

      it "says what starts and stops at a note" do
        arcs = described_class.new(tab)
        found = tab.steps.map { |step| arcs.at(step.shape.places.first, tick: step.tick) }
        expect(found).to(
          eq([[%w[start hammer-on]], [%w[stop hammer-on]], [%w[start pull-off]], [%w[stop pull-off]]])
        )
      end
    end
  end
end
