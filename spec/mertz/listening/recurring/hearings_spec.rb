# typed: false
# frozen_string_literal: true

module Mertz
  module Listening
    module Recurring
      RSpec.describe Hearings do
        let(:phrases) do
          [
            [[0, 60], [48, 64], [96, 67], [144, 64]],
            [[0, 62], [24, 65], [48, 69], [96, 65]],
            [[0, 59], [48, 62], [72, 67], [120, 63]]
          ]
        end

        def bar(places, sure: 0.6) = places.to_h { |place| [place, Repeats::Mark.new(sure:)] }

        def hearings(bars)
          lengths = Array.new(bars.size, 192)
          described_class.new(bars, repeats: Repeats.new(bars, lengths:), lengths:)
        end

        it "finds the measures that are the same" do
          expect(hearings((phrases * 3).map { |places| bar(places) }).groups).to(
            contain_exactly([0, 3, 6], [1, 4, 7], [2, 5, 8])
          )
        end

        it "gives all of them what most of them heard" do
          heard = (phrases * 4).map { |places| bar(places) }
          heard[3] = bar(phrases[0].first(3)).merge(bar([[132, 71]], sure: 0.4))
          together = hearings(heard).together
          expect([0, 3, 6, 9].map { |index| together.fetch(index).keys.sort }).to(all(eq(phrases[0])))
        end

        it "leaves a verse in its own key" do
          higher = phrases.map { |places| places.map { |tick, pitch| [tick, pitch + 2] } }
          heard = (phrases * 2 + higher).map { |places| bar(places) }
          heard[7] = bar(higher[1].first(3))
          together = hearings(heard).together
          expect([1, 7].map { |index| together.fetch(index).keys.sort }).to(eq([phrases[1], higher[1]]))
        end

        it "leaves each measure the bass that it heard clearly, though the others have another" do
          basses = [40, 45, 43, 47]
          heard = basses.map { |pitch| bar(phrases[0]).merge(bar([[0, pitch]], sure: 0.9)) }
          together = hearings(heard).together
          expect(basses.each_index.map { |index| together.fetch(index).keys.map(&:last).min }).to(eq(basses))
        end

        it "says nothing of a measure that comes once" do
          heard = [*phrases, phrases[0]].map { |places| bar(places) }
          expect(hearings(heard).together.keys).to(contain_exactly(0, 3))
        end
      end
    end
  end
end
