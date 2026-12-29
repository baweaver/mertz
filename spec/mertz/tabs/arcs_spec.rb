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

      it "draws a slur over the end of a line in both lines" do
        arcs = described_class.new(tab)
        found = -> (places) { arcs.on(places, right: 100.0).map { |arc| [arc.from, arc.to, arc.string] } }
        expect(found.({0 => 10.0, 12 => 20.0, 24 => 90.0})).to(eq([[10.0, 20.0, 4], [90.0, 100.0, 4]]))
        expect(found.({36 => 70.0})).to(eq([[70.0 - Arcs::CUT, 70.0, 4]]))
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
