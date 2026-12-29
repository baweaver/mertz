# typed: false
# frozen_string_literal: true

module Mertz
  module Tabs
    RSpec.describe Signs do
      # A note in each measure. meters are [measures, beats, beat type].
      def tab_in(*meters, tempos: [[0.0, 60.0]])
        start = 0
        changes = meters.map { |count, beats, type| [start, beats, type].tap { start += count * BAR * beats / type } }
        notes = [[0, BEAT, 60], [start - Mertz::EIGHTH / 2, start, 60]]
        song = blank_song.with(tracks: [notes], tempos:, meters: changes)
        Arranging::Converter.call(song, title: "x", tuning: "standard")
      end

      def meters(...)
        tab = tab_in(...)
        Signs.new(tab).meters.transform_keys { |tick| tab.measure_at(tick).number }
      end

      def tempos(*changes) = Signs.new(tab_in([4, 4, 4], tempos: changes)).tempos

      it "has the meter at the start and where it changes" do
        expect(meters([2, 3, 4], [1, 4, 4], [2, 3, 4])).to eq(1 => [3, 4], 3 => [4, 4], 4 => [3, 4])
      end

      it "reads a short first measure as a pickup" do
        expect(meters([1, 1, 8], [4, 2, 4])).to eq(1 => [2, 4])
      end

      it "leaves out the parts of a measure that was split at a repeat" do
        expect(meters([2, 6, 8], [1, 5, 8], [1, 1, 8], [2, 6, 8])).to eq(1 => [6, 8])
        expect(meters([2, 3, 4], [1, 2, 4], [1, 1, 4], [2, 3, 4])).to eq(1 => [3, 4])
      end

      it "leaves out the length of a cadenza, and a last measure that the pickup shortened" do
        expect(meters([2, 4, 4], [1, 29, 4], [2, 4, 4], [1, 3, 4])).to eq(1 => [4, 4])
      end

      it "has the only tempo of a piece" do
        expect(tempos([0.0, 56.0])).to eq(0 => 56)
      end

      it "doesn't repeat a tempo that is there already" do
        slow = [2.0 * BAR - BEAT, 40.0]
        expect(tempos([0.0, 69.0], slow, [2.0 * BAR, 69.0])).to eq(0 => 69)
        expect(tempos([0.0, 69.0], [2.0 * BAR, 100.0])).to eq(0 => 69, 2 * BAR => 100)
      end
    end
  end
end
