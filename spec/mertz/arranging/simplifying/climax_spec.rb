# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Simplifying
      RSpec.describe Climax do
        # Twenty measures, one note to a beat.
        def piece(high: nil, cues: [])
          notes = Array.new(80) { |beat|
            pitch = high&.cover?(beat / 4 + 1) ? 76 : 60 + beat % 3
            [beat * BEAT, (beat + 1) * BEAT, pitch]
          }
          converter = Converter.new(blank_song.with(tracks: [notes]), title: "x", octaves: false)
          converter.tab(tuning: "standard", markings: Tabs::Markings.new(cues:))
        end

        def cue(measure, dynamic) = Tabs::Cue.new(tick: (measure - 1) * BAR, dynamic:)

        it "finds where the tune is highest, or where it is loudest" do
          expect(Climax.new(piece(high: 13..14)).measures).to eq(13..14)
          loud = [cue(3, "p"), cue(8, "ff"), cue(10, "pp")]
          expect(Climax.new(piece(cues: loud)).measures).to eq(8..9)
        end

        it "finds nothing where nothing stands out, or in a very short piece" do
          expect(Climax.new(piece).measures).to be_nil
          expect(Climax.new(tab_of([[0, 48, 60], [48, 96, 72]])).measures).to be_nil
        end
      end
    end
  end
end
