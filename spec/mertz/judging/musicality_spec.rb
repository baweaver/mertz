# typed: false
# frozen_string_literal: true

module Mertz
  module Judging
    RSpec.describe Musicality do
      # Made once for all of them, since nothing here changes it.
      before(:context) { @tab = Mertz.tab(File.expand_path("../../../corpus/tarrega-claro-de-luna.mid", __dir__)) }

      attr_reader :tab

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
        expect(bad.parts[:rhythm]).to(be_within(1).of(good.parts[:rhythm]))
      end

      it "thinks less of a rhythm in which notes stutter" do
        stuttering = moments.flat_map { |one|
          again = Oddities::Moment.new(tick: one.tick + 6, seconds: one.seconds, measure: one.measure, notes: one.notes)
          [one, again]
        }
        good = described_class.new(moments)
        bad = described_class.new(stuttering)
        expect(bad.answers[:no_stutters]).to(be < good.answers[:no_stutters] - 0.3)
        expect(bad.parts[:rhythm]).to(be < good.parts[:rhythm])
      end

      it "knows a rhythm that comes again from one that doesn't" do
        shuffled = moments.each_with_index.reject { |_, at| (at * at) % 7 == 2 }.map(&:first)
        whole = described_class.new(moments).answers[:shared_rhythms]
        expect(described_class.new(shuffled).answers[:shared_rhythms]).to(be < whole)
      end

      it "has nothing to say about a few notes" do
        expect(described_class.new(moments.first(5)).score).to(eq(0))
      end
    end
  end
end
