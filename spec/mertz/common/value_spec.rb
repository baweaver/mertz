# typed: false
# frozen_string_literal: true

module Mertz
  module Common
    RSpec.describe Value do
      it "makes two things with the same contents equal, also as keys" do
        one, other = Array.new(2) { Theory::PitchClass["Eb"] }
        expect(one).to(be_a(described_class))
        expect([one == other, {one => 1}[other]]).to(eq([true, 1]))
        expect(one).not_to(eq(Theory::PitchClass["D#"]))
      end
    end
  end
end
