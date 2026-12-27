# typed: false
# frozen_string_literal: true

module Mertz
  module Judging
    RSpec.describe Audit do
      # One finger that goes from fret 1 to fret 9 in an eighth note.
      def jump_at(bpm)
        notes = [[0, EIGHTH, 65], [EIGHTH, BEAT, 73]]
        song = Songs::Midi::Song.new(
          tracks: [notes],
          tempos: [[0.0, bpm]],
          meters: [[0, 4, 4]],
          keys: [[0.0, 0]]
        )
        exact = {0 => [[5, 1]], EIGHTH => [[5, 9]]}
        in_folder do |folder|
          path = File.join(folder, "x.musicxml")
          tab = Arranging::Converter
            .new(song, title: "x", octaves: false)
            .tab(tuning: "standard", constraints: Guitar::Constraints.new(exact:))
          File.write(path, tab.musicxml)
          Audit.new(path).impossible
        end
      end

      it "allows a jump that there is time for" do
        expect(jump_at(120.0).values.flatten).to eq(["8-fret jump in an 8th"])
        expect(jump_at(44.0)).to be_empty
      end
    end
  end
end
