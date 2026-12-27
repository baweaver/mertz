# typed: false
# frozen_string_literal: true

module Mertz
  module Voices
    RSpec.describe Trills do
      def song(*notes) = Songs::Midi::Song.new(
        tracks: [notes],
        tempos: [[0.0, 120.0]],
        meters: [[0, 4, 4]],
        keys: [[0.0, 0]]
      )

      def tamed(*notes) = described_class.new(song(*notes)).call.tracks.first

      # Thirty-seconds that go back and forth.
      def trill(low, high, count: 8, long: 6) = Array.new(count) { |at|
        [at * long, at * long + long, at.even? ? low : high]
      }

      it "makes a trill one turn and a long note" do
        expect(tamed(*trill(60, 62))).to(eq([[0, 6, 60], [6, 12, 62], [12, 48, 60]]))
      end

      it "goes on with a long one, slowly enough for a guitar, over a bass that holds" do
        low, high = trill(47, 48, count: 96), trill(68, 69, count: 96)
        notes = tamed(*low.zip(high).flatten(1))
        top = notes.select { |_, _, pitch| pitch > 60 }.drop(3)
        expect(top.map(&:first).each_cons(2).map { |one, other| other - one }.uniq).to(eq([24]))
        expect(top.map(&:last).uniq).to(eq([69, 68]))
        expect(notes.count { |_, _, pitch| pitch < 60 }).to(eq(2 + 3))
      end

      it "does so in two octaves at once" do
        notes = trill(48, 50).zip(trill(60, 62)).flatten(1)
        expect(tamed(*notes).map(&:last).tally).to(eq({48 => 2, 50 => 1, 60 => 2, 62 => 1}))
      end

      it "leaves a slow turn, a short one and a wider figure alone" do
        [trill(60, 62, long: 24), trill(60, 62, count: 4), trill(60, 64)].each do |notes|
          expect(tamed(*notes)).to(eq(notes))
        end
      end
    end
  end
end
