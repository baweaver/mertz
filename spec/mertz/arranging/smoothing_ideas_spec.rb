# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    RSpec.describe Smoothing do
      let(:measures) { Measure.count([[0, 4, 4]], finish: 8 * 192) }
      let(:idea) { [[0, 48, 72], [48, 24, 76], [72, 24, 74], [96, 96, 77]] }

      def at(bar, notes) = notes.map { |start, length, pitch| [bar * 192 + start, bar * 192 + start + length, pitch] }

      def in_bars(notes) = notes
        .group_by { |start, _, _| start / 192 }
        .transform_values { |bar| bar.map { |start, _, pitch| [start % 192, pitch] }.sort }

      describe Smoothing::Ideas do
        def called(tune, others = []) = described_class.new(tune, others:, measures:, freedom: 0.8).call

        it "puts a note back that another voice had, and takes a stray one out" do
          tune = Array.new(8) { |bar| at(bar, idea) }
          tune[3] = at(3, idea.reject { |start, _, _| start == 72 } + [[132, 12, 81]])
          found = in_bars(called(tune.flatten(1), at(3, [[72, 24, 62]])))
          expect(found.fetch(3)).to(eq(found.fetch(0)))
        end

        it "keeps another ending, if nobody heard the usual one" do
          tune = Array.new(8) { |bar| at(bar, bar == 7 ? [*idea.first(3), [96, 96, 72]] : idea) }.flatten(1)
          expect(in_bars(called(tune)).fetch(7).last).to(eq([96, 72]))
        end

        it "goes on from each note to the next" do
          tune = Array
            .new(8) { |bar| at(bar, idea.map { |start, length, pitch| [start, length / 2, pitch] }) }
            .flatten(1)
          found = called(tune)
          expect(found.each_cons(2)).to(all(satisfy { |one, other| one[1] == other.first }))
        end
      end

      describe Smoothing::Figures do
        let(:figure) { [[0, 192, 48], [48, 144, 55], [96, 96, 60], [144, 48, 64]] }

        def called(chosen, heard = chosen)
          tune = Array.new(8) { |bar| at(bar, idea) }.flatten(1)
          described_class.new(chosen, tune:, heard: [*heard, *tune].sort, measures:, freedom: 0.8).call
        end

        it "plays the same under all of them, as full as they usually are" do
          chosen = Array.new(8) { |bar|
            at(bar, bar == 2 ? figure.first(3) : bar == 5 ? [*figure, [120, 72, 67]] : figure)
          }
          found = in_bars(called(chosen.flatten(1), chosen.flatten(1) + at(2, [[144, 48, 64]])))
          expect(found.values.uniq).to(eq([figure.map { |start, _, pitch| [start, pitch] }]))
        end

        it "moves to the chord that was heard" do
          minor = figure.map { |start, length, pitch| [start, length, pitch == 64 ? 63 : pitch] }
          heard = Array
            .new(8) { |bar| at(bar, bar == 4 ? minor.map { |_, _, pitch| [0, 192, pitch] } : figure) }
            .flatten(1)
          chosen = Array.new(8) { |bar| at(bar, bar == 4 ? minor : figure) }.flatten(1)
          expect(in_bars(called(chosen, heard)).fetch(4)).to(eq(minor.map { |start, _, pitch| [start, pitch] }))
        end
      end
    end
  end
end
