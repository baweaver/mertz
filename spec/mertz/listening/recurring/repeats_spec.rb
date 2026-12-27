# typed: false
# frozen_string_literal: true

module Mertz
  module Listening
    module Recurring
      RSpec.describe Repeats do
        # Two phrases of four measures, each with a rhythm and notes of its own.
        let(:phrases) do
          [
            [[0, 60], [48, 64], [96, 67], [144, 64]],
            [[0, 62], [24, 65], [48, 69], [96, 65]],
            [[0, 59], [48, 62], [72, 67], [96, 62], [144, 62]],
            [[0, 60], [96, 64]]
          ]
        end

        def bars(*measures) = measures.map { |places|
          places.to_h { |place| [place, Repeats::Mark.new(sure: 0.6)] }
        }

        def fitted(bars) = described_class.new(bars, lengths: Array.new(bars.size, 192)).call.map { |bar|
          bar.keys.sort
        }

        it "brings back a note that was hardly heard once, because the others have it" do
          heard = bars(*phrases * 4)
          heard[4] = heard[4].merge([48, 64] => Repeats::Mark.new(sure: 0.1))
          expect(fitted(heard)[4]).to(eq(phrases[0]))
        end

        it "drops a weak note that no other measure has, and keeps one that was heard clearly" do
          heard = bars(*phrases * 4)
          weak, clear = [0.35, 0.9].map { |sure| {[120, 73] => Repeats::Mark.new(sure:)} }
          expect(fitted([*heard.first(4), heard[4].merge(weak), *heard.drop(5)])[4]).to(eq(phrases[0]))
          expect(fitted([*heard.first(4), heard[4].merge(clear), *heard.drop(5)])[4]).to(include([120, 73]))
        end

        it "knows a phrase again in another key" do
          up = phrases.map { |places| places.map { |place, pitch| [place, pitch + 5] } }
          heard = bars(*phrases * 2, *up, *phrases, *up)
          heard[8] = heard[8].merge([48, 69] => Repeats::Mark.new(sure: 0.1))
          expect(fitted(heard)[8]).to(eq(up[0]))
        end

        it "leaves measures alone that are like no other" do
          alone = bars(*Array.new(6) { |at| [[at * 12, 50 + at * 3], [at * 12 + 60, 61 + at]] })
          expect(fitted(alone)).to(eq(alone.map { |bar| bar.keys.sort }))
        end
      end
    end
  end
end
