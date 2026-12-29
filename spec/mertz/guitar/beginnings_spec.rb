# typed: false
# frozen_string_literal: true

module Mertz
  module Guitar
    RSpec.describe Beginnings do
      let(:beginnings) { described_class.new }

      # Every part goes on from the state with its own name.
      def through(*parts)
        asked = []
        state = beginnings.through(parts.map { |part| [part] }, [[], []]) { |part, (paths, gone)|
          asked << part.first
          [paths + part, gone]
        }
        [state.first, asked]
      end

      it "only works out what comes after a beginning that it knows" do
        expect(through(:a, :b, :c)).to(eq([%i[a b c], %i[a b c]]))
        expect(through(:a, :b, :d)).to(eq([%i[a b d], %i[d]]))
        expect(through(:a, :b, :c)).to(eq([%i[a b c], []]))
      end

      it "asks again for the same part after another beginning" do
        through(:a, :b)
        expect(through(:c, :b)).to(eq([%i[c b], %i[c b]]))
      end

      it "gives the same tab with it as without it" do
        whole = (0...40).flat_map { |at|
          [40 + at % 5, 57 + at % 7, 64 + at % 4].map { |pitch| [at * 24, at * 24 + 24, pitch] }
        }
        thinner = whole.reject { |start, _, pitch| start > 500 && pitch.between?(55, 63) }
        [thinner, whole, thinner].each do |notes|
          tabs = [nil, beginnings].map { |known|
            song = blank_song.with(tracks: [notes])
            Arranging::Converter.new(song, title: "x", octaves: false, beginnings: known).tab(tuning: "standard")
          }
          expect(tabs.map(&:text).uniq.size).to(eq(1))
          expect(tabs.map { |tab| tab.steps.map(&:ends) }.uniq.size).to(eq(1))
        end
      end
    end
  end
end
