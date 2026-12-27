# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Solo
      RSpec.describe Solo::Registers do
        let(:line) {
          [60, 62, 64, 65, 67, 65, 64, 62].each_with_index.map { |pitch, at| [at * 24, at * 24 + 24, pitch] }
        }

        it "leaves a line that fits where it is" do
          expect(described_class.new { true }.call(line)).to(eq(line.map(&:last)))
        end

        it "leaves out one note that sticks out, and doesn't jump there and back" do
          expect(described_class.new { |_, pitch| pitch.between?(60, 66) }.call(line)).to(
            eq([60, 62, 64, 65, nil, 65, 64, 62])
          )
        end

        it "moves a whole line that has no room" do
          expect(described_class.new { |_, pitch| pitch < 60 }.call(line)).to(eq(line.map { |note| note.last - 12 }))
        end
      end
    end
  end
end
