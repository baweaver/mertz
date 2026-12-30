# frozen_string_literal: true

require "support/printed_page"

module Mertz
  module Scanning
    RSpec.describe Scanning do
      include PrintedPage

      describe Box do
        it "knows how much of two boxes is shared" do
          expect(box(0, 0).overlap(box(5, 0))).to be_within(0.001).of(1 / 3.0)
          expect(box(0, 0).overlap(box(20, 0))).to eq(0)
        end
      end

      describe Merging do
        it "makes two readings of one sign into one, with the odds of both names" do
          merged = described_class.new([mark("note_half", odds: 0.3), mark("note_quarter", x: 1, odds: 0.9)]).call

          expect(merged.map(&:name)).to eq(["note_quarter"])
          expect(merged.first.names.values).to contain_exactly(be_within(0.01).of(0.75), be_within(0.01).of(0.25))
          expect(merged.first.odds).to be_within(0.001).of(0.93)
        end

        it "keeps signs of different kinds apart" do
          expect(described_class.new([mark("note_quarter"), mark("rest_quarter")]).call.size).to eq(2)
        end
      end

      describe Staves do
        it "puts bars that are next to each other on one staff" do
          staves = described_class.new([bar(0, 100), bar(100, 200), bar(0, 200, y: 300)]).call

          expect(staves.map { |staff| [staff.bars.size, staff.space] }).to eq([[2, 10.0], [1, 10.0]])
        end

        it "believes a doubtful staff only with music on it" do
          doubtful = bar(0, 200, y: 300, odds: 0.1)
          notes = [20, 60, 90].map { |x| mark("note_quarter", x:, y: 300) }

          expect(described_class.new([bar(0, 200), doubtful]).call.size).to eq(1)
          expect(described_class.new([bar(0, 200), doubtful, *notes]).call.size).to eq(2)
        end
      end

      describe Systems do
        def staves(*heights) = heights.map { |y| staff([bar(0, 100, y:), bar(100, 200, y:)], y:) }

        it "takes every staff for a line of its own without a brace, as in guitar music" do
          expect(described_class.new([], staves: staves(100, 200, 300)).call.map(&:size)).to eq([1, 1, 1])
        end

        it "joins what a brace joins, and the singer above it" do
          brace = mark("grpSym_brace", x: -10, y: 250, height: 140)

          expect(described_class.new([brace], staves: staves(200, 300)).call.map(&:size)).to eq([2])
          expect(described_class.new([brace], staves: staves(100, 200, 300)).call.map(&:size)).to eq([3])
        end
      end

      describe Bars do
        def lines(marks, bars, without: [])
          one = staff(bars)
          described_class.new([*marks, *notes], staves: [one], without:).call
          one.bars.map { |bar| bar.box.right }
        end

        def notes = [30, 90, 150, 190].map { |x| mark("note_quarter", x:) }

        it "finds a line that was seen, and one where a bar ends and the next begins" do
          expect(lines([mark("barLine_single", x: 60)], [bar(0, 120), bar(120, 200)])).to eq([60, 120, 200])
        end

        it "leaves out a line that the music says isn't one" do
          expect(lines([mark("barLine_single", x: 60)], [bar(0, 120), bar(120, 200)], without: [60.0])).to(
            eq([120, 200])
          )
        end

        it "has no bar for a new key after the last line" do
          expect(lines([mark("barLine_single", x: 200)], [bar(0, 120), bar(120, 240)]).size).to eq(2)
        end
      end

      describe Accidentals do
        def semitones(signs, notes)
          described_class.new(signs, space: 10.0).apply(notes)
          notes.map(&:alteration)
        end

        let(:sharp) { [mark("accid_sharp", x: 20), reading("accid_sharp")] }

        it "holds until the end of the bar, on its own line" do
          notes = [event(x: 40), event(x: 80, y: 90, key: 35), event(x: 120)]

          expect(semitones([sharp], notes)).to eq([1, 0, 1])
        end

        it "doesn't change a note before it, or one that the model is sure of" do
          expect(semitones([sharp], [event(x: 5), event(x: 40, alteration_odds: 0.99)])).to eq([0, 0])
        end
      end

      describe Rhythm do
        def starts(events, length: 4r, **options) = described_class
          .new(events, length:, alone: true, **options)
          .call
          .starts

        it "starts each note where the last one ends, even if the model isn't sure" do
          notes = [event(at: 0), event(at: 1.25, sure: 0.3), event(at: 2), event(at: 3)]

          expect(starts(notes)).to eq([0, 1, 2, 3])
        end

        it "leaves room for a note that was missed" do
          expect(starts([event(at: 0), event(at: 2), event(at: 3)])).to eq([0, 2, 3])
        end

        it "finds triplets that the model sees" do
          said = {tuplets: [0.1, 0.9, *[0.0] * 6]}
          notes = [0, 1 / 3r, 2 / 3r].map { |at| event("note_eighth", at:, **said) } + [event(at: 1)]

          expect(starts(notes, length: 2r)).to eq([0, 1 / 3r, 2 / 3r, 1])
        end
      end

      describe Voices do
        def placed(events, length: 4r)
          voices = described_class.new(events, space: 10.0, shared: false)
          voices.place(length)
          voices
        end

        it "puts the notes of a chord together" do
          voices = placed([event(x: 0), event(x: 3, key: 36, chord: true), event(x: 50, at: 1)])

          expect(voices.lines.fetch(1).map { |one| one.chord.size }).to eq([2, 1])
        end

        it "takes too many fast notes for triplets that nobody marked" do
          notes = Array.new(12) { |index| event("note_eighth", x: index * 20, at: index / 2r, sure: 0.5) }

          expect(placed(notes).finish).to eq(4)
          expect(placed(notes).lines.fetch(1).map(&:tuplet).uniq).to eq([[3, 2]])
        end

        it "leaves notes alone that the model is sure of" do
          notes = Array.new(12) { |index| event("note_eighth", x: index * 20, at: index / 2r, sure: 1.0) }

          expect(placed(notes).lines.fetch(1).map(&:tuplet)).to include(nil)
        end
      end

      describe Meter do
        it "takes the meter in which the notes add up, if the model isn't sure" do
          bars = Array.new(4) { Voices.new(Array.new(3) { |at| event(x: at * 40, at:) }, space: 10.0, shared: false) }

          expect(described_class.new([1.0 / 24] * 24).call(bars)).to eq([3, 4])
        end
      end

      describe Contents do
        def contents(signs, bar_says: {}, before: Setting.new)
          whole = bar(0, 200)
          described_class.new([[whole, reading("measure", **bar_says)], *signs], bar: whole, before:, space: 10.0)
        end

        def note(place, x: 100) = [mark("note_quarter", x:), reading("note_quarter", place:)]

        it "names a note by its place under the clef and the key" do
          key = [mark("keySig_1s", x: 20), reading("keySig_1s")]
          found = contents([key, note(3)], bar_says: {key: 1, clef: "G2"}).events.first

          expect([found.step, found.octave, found.alteration]).to eq(["E", 5, 0])
          expect(contents([key, note(4)], bar_says: {key: 1}).events.first.alteration).to eq(1)
        end

        it "believes a key and a meter only if they are printed" do
          setting = contents([note(0)], bar_says: {key: -2, meter: [3, 4]}).setting

          expect([setting.key, setting.meter]).to eq([0, [4, 4]])
        end

        it "reads the notes after a new clef under that one" do
          bass = [mark("clef_F4", x: 120), reading("clef_F4")]
          found = contents([note(0), bass, note(0, x: 160)])

          expect(found.events.map { |one| [one.step, one.octave] }).to eq([["B", 4], ["D", 3]])
          expect(found.after.clef).to eq("F4")
        end
      end

      describe Ties do
        let(:staves) { [staff([bar(0, 400)])] }

        def tied(arcs, later: 60)
          notes = [event(x: 20, tied: true), event(x: later)]
          [*notes.map(&:mark), *arcs].each { |one| one.staff = 0 }
          described_class.new(arcs, staves:).apply(notes)
          notes.map { |note| [note.tied, note.continues] }
        end

        it "ties two notes with an arc between them, or with nothing against it" do
          expect(tied([mark("curve", x: 40, y: 88, width: 30)])).to eq([[true, false], [false, true]])
          expect(tied([])).to eq([[true, false], [false, true]])
        end

        it "takes an arc that goes on for a slur" do
          expect(tied([mark("curve", x: 90, y: 88, width: 130)])).to eq([[false, false], [false, false]])
        end
      end
    end
  end
end
