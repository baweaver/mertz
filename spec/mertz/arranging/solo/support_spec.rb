# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Solo
      RSpec.describe Support do
        def note(start, stop, pitch) = Sounding.new(start:, stop:, pitch:)

        # homes says how many octaves the tune moved, and with it what is played.
        def support(tune, played, home: 0)
          described_class.new(
            tune,
            played: played.sort_by { |one| [one.start, -one.pitch] },
            measures: Songs::Measure.count([[0, 4, 4]], finish: BAR),
            shift: 0,
            lowest: 40,
            reach: Reach.new("standard"),
            homes: [home] * played.size
          )
        end

        def inner(support) = support.inner(most: 3).map { |one, role| [one.start, one.pitch, role] }

        it "says what an accompaniment can't do without: a note that is struck alone between others" do
          figure = [55, 52, 55].each_with_index.map { |pitch, at| note((at + 1) * 24, (at + 2) * 24, pitch) }
          found = inner(support([note(0, BAR, 67)], [note(0, BAR, 48), *figure]))
          expect(found.map(&:last)).to(eq(%i[step step step]))
        end

        it "puts nothing under a bass that sounds" do
          # The bass has to go up an octave, and would be over the figure if that stayed where it is.
          figure = [45, 47, 45].each_with_index.map { |pitch, at| note((at + 1) * 24, (at + 2) * 24, pitch) }
          made = support([note(0, BAR, 72)], [note(0, BAR, 36), *figure])
          expect(made.bass.map(&:pitch)).to(eq([48]))
          expect(inner(made).map { |_, pitch, _| pitch }).to(eq([57, 59, 57]))
        end

        it "lets the bass of one measure give way to what begins the next" do
          # B flat has no room under the tune but an octave below D sharp, which came before the barline.
          made = described_class.new(
            [note(0, BAR, 57), note(BAR, 2 * BAR, 57)],
            played: [note(BAR - BEAT, BAR, 51), note(BAR, BAR + BEAT, 70), note(BAR + BEAT, BAR + 2 * BEAT, 70)],
            measures: Songs::Measure.count([[0, 4, 4]], finish: 2 * BAR),
            shift: 0,
            lowest: 40,
            reach: Reach.new("standard"),
            homes: [0] * 3
          )
          expect(inner(made).map { |start, pitch, _| [start, pitch] }).to(eq([[BAR, 46], [BAR + BEAT, 46]]))
        end

        it "leaves out a third over a low bass, and keeps it over a higher one" do
          third = -> (low) {
            inner(support([note(0, BAR, 72)], [note(0, BAR, low), note(0, BAR, low + 4)])).map { _1[1] }
          }
          expect([third.call(45), third.call(50)]).to(eq([[], [54]]))
        end

        it "leaves what is played where it was written, though the tune came down" do
          # Both came down an octave. There is room for the figure at its own pitch.
          figure = [43, 47, 43].each_with_index.map { |pitch, at| note((at + 1) * 24, (at + 2) * 24, pitch) }
          made = support([note(0, BAR, 64)], [note(0, BAR, 28), *figure], home: -1)
          expect(inner(made).map { |_, pitch, _| pitch }).to(eq([55, 59, 55]))
        end

        it "doesn't go over a note of the tune that has just stopped" do
          made = support([note(0, 24, 55)], [note(0, BAR, 40), note(24, 48, 59)])
          expect(inner(made).map { |_, pitch, _| pitch }).to(eq([47]))
        end
      end
    end
  end
end
