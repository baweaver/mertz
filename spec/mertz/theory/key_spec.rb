# typed: false
# frozen_string_literal: true

module Mertz
  module Theory
    RSpec.describe Key do
      it "comes from the notes" do
        scale = "A3 B3 C4 D4 E4 D4 C4 B3".split.map { |name| "#{name}:1/2" }.join(" ")
        expect(Key.of(score([scale], ["A3+C4+E4:4"]).notes).to_s).to eq("A minor")
      end
    end
  end
end
