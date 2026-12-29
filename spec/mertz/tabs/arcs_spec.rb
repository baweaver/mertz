# typed: false
# frozen_string_literal: true

module Mertz
  module Tabs
    RSpec.describe Arcs do
      it "draws a slur over the end of a line in both lines" do
        place = [60, 4, 1]
        arcs = described_class.new({[12, 62] => [0, place], [48, 62] => [36, place]})
        found = -> (places) { arcs.on(places, right: 100.0).map { |arc| [arc.from, arc.to, arc.string] } }
        expect(found.({0 => 10.0, 12 => 20.0, 36 => 90.0})).to(eq([[10.0, 20.0, 4], [90.0, 100.0, 4]]))
        expect(found.({48 => 70.0})).to(eq([[70.0 - Arcs::CUT, 70.0, 4]]))
      end
    end
  end
end
