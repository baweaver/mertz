# typed: false
# frozen_string_literal: true

module Mertz
  module Grading
    RSpec.describe Abrsm do
      it "says less for a short piece than for a long one" do
        line = -> (count) {
          notes = Array.new(count) { |beat|
            [beat * BEAT, (beat + 1) * BEAT, 55 + (beat * beat * 7 + beat / 4) % 17]
          }
          tab_of(notes, octaves: false)
        }
        expect(Abrsm.name(line[8])).to eq("about ABRSM Grade 1")
        expect(Abrsm.estimate(line[400])).to be > Abrsm.estimate(line[8]) + 2
        expect(Abrsm.accidentals(line[40])).to be_between(0, 1)
      end

      it "rises more slowly past Grade 7" do
        expect(Abrsm.bent(6.0)).to eq(6.0)
        expect(Abrsm.bent(12.0)).to be_between(9.0, 10.5)
        expect(Abrsm.unbent(Abrsm.bent(12.0))).to be_within(0.001).of(12.0)
      end
    end
  end
end
