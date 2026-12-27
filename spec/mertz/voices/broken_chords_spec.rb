# typed: false
# frozen_string_literal: true

module Mertz
  module Voices
    RSpec.describe BrokenChords do
      let(:figure) { (0...24).map { |at| [at * 16, at * 16 + 16, [76, 83, 80, 88][at % 4]] } }
      let(:tune) { [59, 61, 59, 57].each_with_index.map { |pitch, at| [at * 96, at * 96 + 96, pitch] } }

      it "finds a figure over a tune that sings" do
        expect(described_class.in([*figure, *tune].sort)).to(eq(figure.to_set { |start, _, pitch| [start, pitch] }))
      end

      it "judges a figure as a whole, though the tune rests and the hand takes steps on the way" do
        stepping = figure.each_with_index.map { |(start, stop, pitch), at|
          at.between?(9, 13) ? [start, stop, 80 + at % 2] : [start, stop, pitch]
        }
        resting = tune.reject { |start, _, _| start == 96 }
        found = described_class.in([*stepping, *resting].sort)
        expect(found.size).to(eq(figure.size))
      end

      it "has the first note of a beat that the same hand holds, though it is as slow as the tune" do
        beats = [96, 144]
        held = beats.map { |start| [start, start + 48, 74] }
        moving = [*tune.reject { |start, _, _| start == 96 }, *beats.map { |start| [start, start + 48, 61] }]
        rest = figure.reject { |start, _, _| beats.include?(start) }
        found = described_class.in([*rest, *held, *moving].sort)
        expect(found).to(eq([*rest, *held].to_set { |start, _, pitch| [start, pitch] }))
      end

      it "has such notes also while a note of the tune rings on" do
        beats = [144, 240]
        held = beats.map { |start| [start, start + 48, 74] }
        rest = figure.reject { |start, _, _| beats.include?(start) }
        found = described_class.in([*rest, *held, *tune].sort)
        expect(found).to(include(*held.map { |start, _, pitch| [start, pitch] }))
      end

      it "stops where another figure starts" do
        after = [[384, 394, 71], [392, 432, 47], [396, 432, 64]]
        found = described_class.in([*figure, *tune, *after].sort)
        expect(found.map(&:first).max).to(be < 384)
      end

      it "leaves a figure alone that has a tune on top of it already, whatever the bass does" do
        nocturne = [88, 90, 88, 87].each_with_index.map { |pitch, at| [at * 96, at * 96 + 96, pitch] }
        expect(described_class.in([*figure.map { |start, stop, pitch| [start, stop, pitch - 24] }, *nocturne].sort)).to(
          be_empty
        )
        song = [*figure, *tune, *nocturne.map { |start, stop, pitch| [start, stop, pitch + 2] }]
        expect(described_class.in(song.sort)).to(be_empty)
      end

      it "finds none where nothing else is there, or where it is a scale" do
        scale = (0...24).map { |at| [at * 16, at * 16 + 16, 60 + at] }
        expect(described_class.in(figure)).to(be_empty)
        expect(described_class.in([*scale, *tune].sort)).to(be_empty)
      end
    end
  end
end
