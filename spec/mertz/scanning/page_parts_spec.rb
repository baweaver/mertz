# frozen_string_literal: true

require "support/printed_page"

module Mertz
  module Scanning
    RSpec.describe Scanning do
      include PrintedPage

      describe Weighing do
        it "turns what a model says into odds" do
          expect(described_class.odds([0.0, 0.0])).to eq([0.5, 0.5])
          expect(described_class.odds([1000.0, 0.0]).first).to be_within(0.001).of(1)
          expect(described_class.yes(0.0)).to eq(0.5)
        end
      end

      describe Event do
        it "knows its name and how long it lasts" do
          note = event("note_eighth", key: 28, dots: 1)

          expect([note.step, note.octave, note.length]).to eq(["C", 4, 3 / 4r])
          expect(event("note_eighth", tuplet: [3, 2]).length).to eq(1 / 3r)
        end
      end

      describe Layout do
        it "gives each sign its staff and its bar" do
          note, far = mark("note_quarter", x: 150), mark("note_quarter", x: 50, y: 600)
          layout = described_class.new([bar(0, 100), bar(100, 200), mark("note_quarter", x: 50), note, far])

          expect([note.staff, note.bar]).to eq([0, 1])
          expect(layout.marks).not_to include(far)
        end

        it "puts a note between two staves where its place makes sense" do
          high = Traits.new(
            place: 14,
            place_odds: 1.0,
            dots: [1.0, 0.0, 0.0, 0.0],
            voices: [1.0, 0.0, 0.0, 0.0],
            graces: [1.0, 0.0, 0.0],
            stems: [1.0, 0.0, 0.0]
          )
          note = mark("note_quarter", x: 50, y: 230, traits: high)
          described_class.new(
            [bar(0, 100), bar(0, 100, y: 300), mark("note_quarter", x: 80), mark("note_quarter", x: 80, y: 300), note]
          )

          expect(note.staff).to eq(1)
        end
      end

      describe Tokens do
        it "puts a bar before what is in it, and says where in the bar that is" do
          layout = Layout.new([bar(0, 100), mark("note_quarter", x: 75), mark("rest_quarter", x: 25)])
          tokens = described_class.new(layout)
          seen = tokens.of(tokens.marks)

          expect(tokens.marks.map(&:family)).to eq(%w[measure rest note])
          expect(seen.fetch(:geo).first.map { |places| places[1] }).to eq([0.5, 0.25, 0.75])
          expect(seen.fetch(:pos_v)).to eq([[-99, -99, -99]])
        end
      end

      # Bars of one staff, by when their quarter notes start.
      def measures(*bars, line: "barLine_single")
        one = staff(Array.new(bars.size) { |index| bar(index * 100, (index + 1) * 100) })
        bars.each_with_index.map do |starts, index|
          whole = one.bars[index]
          notes = starts.map { |at|
            [mark("note_quarter", x: index * 100 + 10 + at * 20), reading("note_quarter", at:)]
          }
          signs = [[whole, reading("measure")], *notes, [mark(line, x: whole.box.right), reading(line)]]
          contents = Contents.new(signs, bar: whole, before: Setting.new, space: 10.0)
          voices = Voices.new(contents.events, space: 10.0, shared: false).tap { |all| all.place(4r) }
          Measure.new(
            cells: {0 => Cell.new(staff: one, contents:, voices:, meter: [4, 4], endings: [], ending_stops: false)},
            first: index.zero?
          )
        end
      end

      describe FalseLines do
        it "names the lines between bars that are one bar together" do
          expect(described_class.new(measures([0, 1], [0, 1], [0, 1, 2, 3])).call).to eq([100.0])
        end

        it "leaves full bars alone, and a part that ends in the middle of one" do
          expect(described_class.new(measures([0, 1, 2, 3], [0, 1])).call).to eq([])
          expect(described_class.new(measures([0, 1], [0, 1], line: "barLine_double")).call).to eq([])
        end
      end

      describe Engraving do
        it "writes the bars as MusicXML that Mertz reads" do
          written = described_class.new(measures([0, 1, 2, 3], [0, 2, 3]), players: [[0]]).to_s
          in_folder do |folder|
            path = File.join(folder, "a.musicxml")
            File.write(path, written)
            score = Scores::Score.new(path)

            expect(score.notes.map(&:onset)).to eq([0, 1, 2, 3, 4, 6, 7])
            expect(score.bars.map(&:finish)).to eq([4, 8])
          end
        end
      end

      describe Assembly do
        it "carries the key and the clef on to the bars after them" do
          first, second = bar(0, 200), bar(200, 400)
          key = mark("keySig_1s", x: 20)
          notes = [100, 300].map { |x| mark("note_quarter", x:) }
          layout = Layout.new([first, second, key, *notes])
          said = {first => reading("measure", key: 1, clef: "F4"), key => reading("keySig_1s")}.compare_by_identity
          readings = layout.marks.to_h { |one| [one, said[one] || reading(one.name)] }.compare_by_identity
          bars = described_class.new([Scanner::Sheet.new(marks: [], layout:, readings:)]).call

          expect(bars.map { |one| one.top.contents.setting }.map { |setting| [setting.key, setting.clef] }).to(
            eq([[1, "F4"]] * 2)
          )
        end
      end
    end
  end
end
