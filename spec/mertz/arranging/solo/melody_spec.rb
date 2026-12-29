# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Solo
      RSpec.describe Melody do
        # A quarter note, and after a rest of a half another.
        let(:notes) { [[0, 48, 69], [144, 192, 72]].map { |start, stop, pitch| Sounding.new(start:, stop:, pitch:) } }
        let(:melody) { described_class.new(notes) }

        it "knows what it strikes, what sounds and what the ear still has" do
          ticks = [0, 24, 48, 95, 96, 144]
          expect(ticks.map { |tick| melody.struck_at(tick) }).to(eq([[69], [], [], [], [], [72]]))
          expect(ticks.map { |tick| melody.at(tick)&.pitch }).to(eq([69, 69, nil, nil, nil, 72]))
          expect(ticks.map { |tick| melody.heard_at(tick)&.pitch }).to(eq([69, 69, 69, 69, nil, 72]))
        end

        it "says the same when it is asked again" do
          answers = Array.new(2) { [melody.at(96), melody.heard_at(95), melody.struck_at(0)] }
          expect(answers.uniq.size).to(eq(1))
        end

        it "lists its strikes" do
          expect(melody.strikes).to(eq(Set[[0, 69], [144, 72]]))
        end
      end
    end
  end
end
