# typed: false
# frozen_string_literal: true

module Mertz
  module Listening
    module Recurring
      RSpec.describe RhythmBook do
        let(:usual) { [0, 48, 72, 96, 144] }

        def mark(sure = 0.6) = Repeats::Mark.new(sure:)

        def bar(places, pitch: 60) = places.to_h { |place| [[place, pitch], mark] }

        def rhythms(bars, heard: bars)
          described_class.new(bars, heard:, lengths: Array.new(bars.size, 192)).call.map { |one|
            one.keys.map(&:first).uniq.sort
          }
        end

        it "puts a note that is a sixteenth off where it belongs" do
          expect(rhythms([*Array.new(6) { bar(usual) }, bar([0, 48, 84, 96, 144])]).last).to(eq(usual))
        end

        it "fills in a note that is missing, from the nearest measure in the same rhythm" do
          bars = [*Array.new(6) { bar(usual) }, bar(usual - [72])]
          expect(described_class.new(bars, heard: bars, lengths: Array.new(7, 192)).call.last.keys).to(
            include([72, 60])
          )
        end

        it "keeps a rhythm that is really another one" do
          other = [0, 24, 36, 60, 84, 108, 120, 168]
          expect(rhythms([*Array.new(6) { bar(usual) }, bar(other)]).last).to(eq(other))
        end

        it "has nothing to say about a meter with few measures" do
          expect(rhythms([bar([0, 12]), bar([0, 24]), bar([0, 36])])).to(eq([[0, 12], [0, 24], [0, 36]]))
        end
      end
    end
  end
end
