# frozen_string_literal: true

require "support/printed_page"

module Mertz
  module Scanning
    RSpec.describe Scanner do
      include PrintedPage

      # What the second model says about each sign.
      let(:said) { {}.compare_by_identity }

      def sign(name, x:, y: 100, **words)
        mark(name, x:, y:).tap { |one| said[one] = reading(name, **words) }
      end

      # Four quarter notes in each bar of this many pixels, from the left.
      def notes(count, from: 0, width: 200)
        Array.new(count) { |index| sign("note_quarter", x: from + 30 + index * width / 4, at: index) }
      end

      def common_time = Vocabulary::METERS.map { |meter| meter == [4, 4] ? 1.0 : 0.0 }

      # The score that Mertz makes of these signs.
      def score(marks)
        allow(Finder).to(
          receive(:new).and_return(Finder.allocate.tap { |one| allow(one).to(receive(:call).and_return(marks)) })
        )
        weigher = Weigher.allocate
        allow(weigher).to(
          receive(:call) { |layout|
            layout.marks.to_h { |one| [one, said[one] || reading("measure", meters: common_time)] }.compare_by_identity
          }
        )
        allow(Weigher).to(receive(:new).and_return(weigher))
        allow(Page).to(
          receive(:open) { |_, **, &block| block.call([Page.new(path: "page.png", width: 1, height: 1)]) }
        )
        in_folder do |folder|
          path = File.join(folder, "read.musicxml")
          File.write(path, described_class.new.call("page.png"))
          Source.open(path)
        end
      end

      def bars(count, width: 200) = Array.new(count) { |index| bar(index * width, (index + 1) * width) }

      def starts(source) = source.song.notes.map { |note| note.first / BEAT.to_f }

      it "makes a score of the signs on a page" do
        source = score([*bars(2), *notes(4), *notes(4, from: 200)])

        expect(starts(source)).to eq((0..7).to_a)
        expect(source.song.measures.size).to eq(2)
      end

      it "plays a part again if there is a repeat sign, and not for a thick line at the very end" do
        middle = sign("barLine_repeat_end", x: 200)
        marks = [*bars(2), *notes(4), *notes(4, from: 200)]

        expect(starts(score([*marks, middle])).size).to eq(12)

        thick = Mark.new(names: {Vocabulary::INDEX.fetch("barLine_repeat_end") => 1.0}, odds: 0.7, box: box(385, 80))
        said[thick] = reading("barLine_repeat_end")
        expect(starts(score([*marks, thick])).size).to eq(8)
      end

      it "makes one bar of two that are too short, with a wavy line between them" do
        halves = [*notes(2, width: 400), *notes(2, from: 200, width: 400)]
        source = score([*bars(3), *halves, *notes(4, from: 400), sign("barLine_single", x: 200)])

        expect(source.song.measures.size).to eq(2)
      end

      it "says so if there is no music on the page" do
        expect { score([]) }.to raise_error(Error, /no music/)
      end
    end
  end
end
