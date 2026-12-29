# typed: false
# frozen_string_literal: true

module Mertz
  module Scores
    RSpec.describe Signs do
      def signs(text, size: 4) = Signs.new(REXML::Document.new(text), size:)

      it "finds repeats and brackets, and how far those go" do
        found = signs(signed(["|:"], ["[1"], ["1]", ":|"], ["[2"]))
        expect([found.starts.to_a, found.ends]).to eq([[0], {2 => 2}])
        expect(found.groups.map { |group| group.map { |one| [one.first, one.last, one.times] } })
          .to eq([[[1, 2, [1]], [3, 3, [2]]]])
      end

      it "takes a sign after the last note for the next measure" do
        found = signs(signed([], ["<direction><direction-type><segno/></direction-type></direction>"], [], ["D.S."]))
        expect(found.target).to eq(2)
      end

      it "doesn't take the symbol next to To Coda for the coda" do
        found = signs(
          signed(["To Coda", "<direction><direction-type><coda/></direction-type></direction>"], [], ["coda"], [])
        )
        expect(found.coda).to eq([0, 2])
      end

      it "has nothing to say about words that aren't signs" do
        expect(signs(signed(["Fine"], ["sin al fine"], ["coda"], ["dolce"])).any?).to be(false)
      end
    end
  end
end
