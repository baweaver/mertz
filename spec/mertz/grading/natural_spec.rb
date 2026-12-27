# typed: false
# frozen_string_literal: true

module Mertz
  module Grading
    RSpec.describe Natural do
      it "says how hard the music is as written, and what a tab keeps" do
        full = tab_of(Array.new(8) { |beat| [beat * BEAT, (beat + 1) * BEAT, 60] })
        natural = Natural.of(full)
        expect(natural.kept(full)).to eq(1.0)
        expect(natural.to_s).to eq(full.grade.strain.round.to_s)
        expect(natural.with(strain: 61.2, out_of_reach: 0.17).to_s).to(
          eq(
            "61, with 17% of the notes out of reach"
          )
        )
      end
    end
  end
end
