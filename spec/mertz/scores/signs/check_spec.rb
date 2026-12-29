# typed: false
# frozen_string_literal: true

module Mertz
  module Scores
    class Signs
      RSpec.describe Check do
        def problem(*measures)
          Check.new(Signs.new(REXML::Document.new(signed(*measures)), size: measures.size)).problem
        end

        it "finds none in signs that fit together" do
          expect(problem(["|:"], ["[1", ":|"], ["[2"], ["D.C."])).to be_nil
        end

        it "says where the first one is" do
          found = problem([], ["|:"], ["|:"], [":|"])
          expect([found.index, found.reason]).to eq([1, "a repeat starts that has no end"])
        end
      end
    end
  end
end
