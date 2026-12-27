# typed: false
# frozen_string_literal: true

module Mertz
  module Listening
    module Recurring
      RSpec.describe Passages do
        # The same measure of eighths over a bass, again and again. In the fourth one a note is nearly gone.
        let(:notes) do
          Array
            .new(12) { |bar|
              eighths = [72, 76, 79, 76, 74, 77, 81, 77].each_with_index.map { |pitch, at|
                faint = bar == 3 && at == 5
                [pitch, bar * 2 + at * 0.25, bar * 2 + at * 0.25 + 0.24, faint ? 0.15 : 0.8, faint ? 0.4 : 0.8]
              }
              [*eighths, [40, bar * 2, bar * 2 + 1.9, 0.95, 0.9], [52, bar * 2 + 1, bar * 2 + 1.9, 0.9, 0.8]]
            }
            .flatten(1)
        end

        let(:reading) { Sections::Reading.new(Listening.frames_of(notes, length: 25.0)) }

        it "gives back a note that was nearly gone, from the measures around it" do
          near = reading.notes.select { |note| note.pitch == 77 && (reading.grid.time_of(note.at) - 7.25).abs < 0.1 }
          expect(near.size).to(eq(1))
        end

        it "takes only places on the pulse, and each note once" do
          places = reading.notes.map { |note| [note.at, note.pitch] }
          expect(places.uniq).to(eq(places))
          expect(places.map { |at, _| at % 0.5 }).to(all(eq(0)))
        end
      end
    end
  end
end
