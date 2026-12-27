# typed: false
# frozen_string_literal: true

module Mertz
  module Teaching
    RSpec.describe Insights do
      def from_corpus(name) = Mertz.tab(File.expand_path("../../../corpus/#{name}.mid", __dir__))
      def ids(tab) = Insights.techniques(tab).map(&:id)

      # The same arpeggio in every measure.
      def arpeggio(measures:)
        tab_of(
          (0...measures).flat_map { |measure|
            [48, 55, 60, 64, 60, 55, 60, 64].each_with_index.map { |pitch, index|
              start = measure * BAR + index * BEAT / 2
              [start, start + BEAT / 2, pitch]
            }
          },
          octaves: false
        )
      end

      it "finds the tremolo in Carcassi's study of it, and its fingers" do
        found = Insights.techniques(from_corpus("carcassi-op60-no7"))
        tremolo = found.find { |one| one.id == :tremolo }
        expect(tremolo.pattern).to eq("p a m i")
        expect(tremolo.practice).to include("evenly")
      end

      it "says that an arpeggio study is about arpeggios" do
        first = Insights.techniques(arpeggio(measures: 8)).first
        expect([first.id, first.central?, first.places]).to eq([:arpeggio, true, [1..8]])
        expect(first.pattern).to start_with("p")
      end

      it "finds a barre, a stretch and a high passage" do
        tab = tab_of(
          [[0, BAR, 45], [0, BAR, 52], [0, BAR, 57], [0, BAR, 60], [BAR, 2 * BAR, 80], [2 * BAR, 3 * BAR, 81]],
          octaves: false
        )
        shape = Guitar::Hand.yardstick.finger([[41, 0, 1], [48, 1, 3], [53, 2, 3], [57, 3, 2], [60, 4, 1], [65, 5, 1]])
        first = tab.steps.first
        barred = Guitar::Step.new(tick: 0, ends: shape.pitches.to_h { |pitch| [pitch, BAR] }, shape:, cost: 0.0)
        found = Insights::Techniques.new(tab.replaced([barred, *tab.steps.drop(1)])).call
        expect(first.tick).to eq(0)
        expect(found).to include(full_barre: [0], big_chord: [0], high: [BAR, 2 * BAR])
      end

      it "has advice for everything it can find" do
        finder = Insights::Techniques.new(arpeggio(measures: 2))
        names = %i[fretting plucking].flat_map { |hand| finder.send(hand).keys }
        expect(Insights::ADVICE.keys.map(&:to_sym)).to match_array(names)
        expect(Insights::ADVICE.values.map(&:keys).uniq).to eq([%w[name why practice]])
      end

      it "finds the part that comes back" do
        tune = [64, 65, 67, 69, 71, 72, 71, 69]
        notes = [*tune.first(4), *tune.last(4), *tune.first(4)].each_with_index.map { |pitch, index|
          [index * BAR, (index + 1) * BAR, pitch]
        }
        form = Insights::Form.new(tab_of(notes))
        expect(form.returns.map { |one| [one.first, one.again] }).to eq([[1..4, 9..12]])
        expect(form.new_share).to be_within(0.01).of(0.67)
        expect(Insights.ideas(tab_of(notes)).first).to include("Measures 1–4 come back at 9")
      end

      it "makes a plan that starts with the plucking" do
        expect(Insights.plan(arpeggio(measures: 8)).first).to match(/open strings first: p/)
      end

      it "leaves out what only happens once" do
        expect(ids(tab_of([[0, 48, 64], [48, 96, 65]]))).to be_empty
      end
    end
  end
end
