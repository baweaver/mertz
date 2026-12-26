# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    RSpec.describe Musicality do
      let(:tab) { Mertz.tab(File.expand_path("../../../corpus/tarrega-claro-de-luna.mid", __dir__)) }

      # With the highest note as the tune, and after what the block does to each moment.
      def moments(&change)
        sung = Oddities.moments(tab).map { |one|
          top = one.notes.map(&:pitch).max
          notes = one.notes.map { |note|
            Oddities::Note.new(pitch: note.pitch, stop: note.stop, tune: note.pitch == top)
          }
          Oddities::Moment.new(tick: one.tick, seconds: one.seconds, measure: one.measure, notes:)
        }
        change ? sung.each_with_index.map(&change) : sung
      end

      it "has a scale for every question, from nothing to everything" do
        expect(described_class.scales.keys).to(match_array(described_class::PARTS.values.flatten))
        expect(described_class.scales.values).to(
          all(satisfy { |weight, none, full| weight.between?(0, 1) && none < full })
        )
      end

      it "thinks well of written music, and less of it once the tune jumps about" do
        random = Random.new(3)
        jumping = moments { |one, _|
          notes = one.notes.map { |note|
            Oddities::Note.new(
              pitch: note.pitch + (note.tune ? [0, 12, -12, 7].sample(random:) : 0),
              stop: note.stop,
              tune: note.tune
            )
          }
          Oddities::Moment.new(tick: one.tick, seconds: one.seconds, measure: one.measure, notes:)
        }
        good = described_class.new(moments)
        bad = described_class.new(jumping)
        expect(good.score).to(be > 60)
        expect(bad.parts[:tune]).to(be < good.parts[:tune] - 25)
        expect(bad.parts[:rhythm]).to(eq(good.parts[:rhythm]))
      end

      it "has nothing to say about a few notes" do
        expect(described_class.new(moments.first(5)).score).to(eq(0))
      end
    end
  end
end
