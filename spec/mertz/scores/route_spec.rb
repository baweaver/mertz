# typed: false
# frozen_string_literal: true

module Mertz
  module Scores
    RSpec.describe Route do
      # The measures as they are played, counted from 1 as on the page.
      def order(*measures) = score_from(signed(*measures)).route.order.map { |index| index + 1 }

      def said(*measures)
        route = score_from(signed(*measures)).route
        route.describe(route.order, count: 1..route.order.size)
      end

      def passage(numbers, *measures) = score_from(signed(*measures)).route.passage(numbers).map { |index| index + 1 }

      describe "repeats" do
        it "is nothing for a score without signs" do
          expect(score_from(signed([], ["Fine"], ["rit. al fine"], [])).route).to be_nil
        end

        it "plays twice what is between two signs" do
          expect(order([], ["|:"], [":|"], [])).to eq([1, 2, 3, 2, 3, 4])
        end

        it "goes back to the beginning from an end without a start" do
          expect(order([], [":|"], [])).to eq([1, 2, 1, 2, 3])
        end

        it "goes back to the end of the repeat before it" do
          expect(order([], [":|"], [], [":|"], [])).to eq([1, 2, 1, 2, 3, 4, 3, 4, 5])
        end

        it "plays it as often as the score says" do
          expect(order(["|:", ":|3"], [])).to eq([1, 1, 1, 2])
        end
      end

      describe "endings" do
        it "never plays two in a row" do
          expect(order(["|:"], ["[1", "1]", ":|"], ["[2", "2]"], [])).to eq([1, 2, 1, 3, 4])
        end

        it "takes an ending for several times through" do
          expect(order([], ["[1, 2", "1, 2]", ":|3"], ["[3", "3]"], [])).to eq([1, 2, 1, 2, 1, 3, 4])
          expect(order([], ["[1-2", "1-2]", ":|"], ["[3", "3]"])).to eq([1, 2, 1, 2, 1, 3])
        end

        it "takes the last of three without a sign of its own" do
          expect(order([], ["[1", ":|"], ["[2", ":|"], ["[3"], [])).to eq([1, 2, 1, 3, 1, 4, 5])
        end

        it "goes on past a single one" do
          expect(order([], ["[1", "1]", ":|"], [])).to eq([1, 2, 1, 3])
        end

        it "takes endings of several measures, and a repeat after them without a start" do
          expect(order([], ["[1"], ["1]", ":|"], ["[2"], ["2]"], [], [":|"]))
            .to eq([1, 2, 3, 1, 4, 5, 6, 7, 6, 7])
        end
      end

      describe "jumps" do
        it "goes back to the beginning and stops at Fine" do
          expect(order([], ["Fine"], [], ["D.C. al Fine"])).to eq([1, 2, 3, 4, 1, 2])
        end

        it "goes back to the sign, and from there to the coda" do
          expect(order([], ["segno"], ["To Coda"], ["D.S. al Coda"], ["coda"], []))
            .to eq([1, 2, 3, 4, 2, 3, 5, 6])
        end

        it "leaves at the first of two coda signs" do
          expect(order([], ["coda"], ["D.C. al Coda"], ["coda"])).to eq([1, 2, 3, 1, 2, 4])
        end

        it "does not repeat again after a jump, and takes the last ending" do
          expect(order(["|:"], ["[1", "1]", ":|"], ["[2", "2]", "Fine"], ["Da Capo al Fine"]))
            .to eq([1, 2, 1, 3, 4, 1, 3])
        end

        it "reads what only the playback is told" do
          expect(order([], ["<sound fine='yes'/>"], ["<sound dacapo='yes'/>"])).to eq([1, 2, 3, 1, 2])
        end
      end

      describe "signs that don't fit together" do
        {
          "a repeat without an end" => [[["|:"], [], []], [1, 2, 3], "a repeat starts that has no end"],
          "one repeat inside another" => [
            [["|:"], ["|:"], [":|"], [":|"]],
            [1, 2, 3, 4],
            "in measure 1, a repeat starts that has no end"
          ],
          "an ending without a repeat" => [
            [[], ["[1", "1]"], ["[2", "2]"], []],
            [1, 3, 4],
            "in measure 2, an ending has no repeat sign"
          ],
          "endings with the same number" => [
            [[], ["[1", "1]", ":|"], ["[1", "1]"]],
            [1, 3],
            "aren't numbered from 1 up"
          ],
          "an ending without a number" => [[[], ["[", "]", ":|"], ["[2", "2]"]], [1, 3], "aren't numbered"],
          "a repeat inside an ending" => [
            [[], ["[1", ":|"], ["1]", ":|"], ["[2", "2]"]],
            [1, 4],
            "a repeat sign stands inside an ending"
          ],
          "a million times" => [[[":|1000000"], []], [1, 2], "a repeat goes on for 1000000 times"],
          "a jump to no sign" => [[[], ["D.S. al Fine"], ["Fine"]], [1, 2, 3], "leads to a sign that isn't there"],
          "a jump to no Fine" => [[[], ["D.C. al Fine"]], [1, 2], "leads to a Fine that isn't there"],
          "a jump to no coda" => [[[], ["D.C. al Coda"]], [1, 2], "leads to a Coda that isn't there"],
          "two jumps" => [[[], ["D.C."], ["D.C."]], [1, 2, 3], "one of several jumps"],
          "a jump that is never reached" => [
            [[], ["[1", "1]", ":|", "D.C."], ["[2", "2]"]],
            [1, 3],
            "a jump stands where it is never reached"
          ],
          "a sign in the middle of a measure" => [
            [[], ["<barline location='middle'><repeat direction='backward'/></barline>"]],
            [1, 2],
            "stands inside the measure"
          ]
        }.each do |name, (measures, expected, reason)|
          it "plays each measure once and says so for #{name}" do
            expect(order(*measures)).to eq(expected)
            expect(said(*measures)).to include("can't be followed", reason)
          end
        end

        it "ignores a repeat that would start after the end" do
          expect(order([":|"], ["<barline location='right'><repeat direction='forward'/></barline>"]))
            .to eq([1, 1, 2])
        end

        it "comes to an end whatever the signs are" do
          signs = ["|:", ":|", ":|3", "[1", "1]", "[2", "2]", "Fine", "D.C. al Fine", "D.S. al Coda", "segno", "coda"]
          random = Random.new(1)
          300.times do
            measures = Array.new(6) { signs.sample(random.rand(4), random:) }
            route = score_from(signed(*measures)).route or next
            expect(route.order.size).to be_between(1, 6 * 4)
            expect(route.describe(route.order, count: 1..2)).not_to be_empty
          end
        end
      end

      describe "#describe" do
        it "names the measures on the page, and how to have each part once" do
          expect(said([], [":|"], [])).to(
            eq(
              "Wrote out the repeats: measures 1-2, 1-3 of the score, counted here as 1-5. " \
                "To play what comes again only once, add --measures 1-3."
            )
          )
        end

        it "doesn't offer that where two endings need the music twice" do
          expect(said([], ["[1", ":|"], ["[2"])).to(
            eq(
              "Wrote out the repeats: measures 1-2, 1, 3 of the score, counted here as 1-4."
            )
          )
        end

        it "counts what comes again and again" do
          expect(said([], [":|4"])).to include("measures 1-2 (4 times) of the score")
        end
      end

      describe "#passage" do
        let(:endings) { [[], [], ["[1", "1]", ":|"], ["[2", "2]"], []] }

        it "plays once what is the same again" do
          expect(passage(1..3, [], [":|"], [])).to eq([1, 2, 3])
          expect(passage(2..3, [], [], [":|"], [])).to eq([2, 3])
          expect(passage(1..4, [], ["Fine"], [], ["D.C. al Fine"])).to eq([1, 2, 3, 4])
        end

        it "goes back for a second ending" do
          expect(passage(2..4, *endings)).to eq([2, 3, 2, 4])
        end

        it "keeps one of two endings if that is all there is" do
          expect(passage(3..4, *endings)).to eq([3])
          expect(passage(4..5, *endings)).to eq([4, 5])
        end

        it "keeps two of the three times through that are different" do
          expect(passage(1..3, [], ["[1, 2", ":|3"], ["[3"])).to eq([1, 2, 1, 3])
        end
      end

      describe "#numbers" do
        def numbers(*printed)
          text = signed(*printed.map { [] }, [":|"])
          printed.each_with_index { |number, index| text = text.sub("number='#{index + 1}'", "number='#{number}'") }
          score_from(text).route.numbers.first(printed.size)
        end

        it "gives the second half of a measure the number of the first" do
          expect(numbers(1, 2, "X1", 3)).to eq([1, 2, 2, 3])
        end

        it "counts where the page starts over" do
          expect(numbers(1, 2, 1, 2)).to eq([1, 2, 3, 4])
        end
      end
    end
  end
end
