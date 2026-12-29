# typed: false
# frozen_string_literal: true

module Mertz
  module Scores
    RSpec.describe GuitarPage do
      include ScoreHelpers

      # A bass that is held under two higher notes, over an open string or not.
      let(:thumb) { ["E5:1 G5:1 B5:1 E5:1", "E3:4"] }

      # Whether a score in one part is taken for guitar music. name is what the part is called, and clef more to print in it.
      def guitar?(voices, name: "", sound: nil, clef: "", more: "")
        plain = score(voices, clef: true).document.to_s
        instrument = "<midi-instrument id='P1-I1'><midi-program>#{sound}</midi-program></midi-instrument>" if sound
        parts = "<part-list><score-part id='P1'><part-name>#{name}</part-name>#{instrument}</score-part></part-list>"
        text = plain
          .sub("<part ", "#{parts}<part ")
          .sub("<line>2</line>", "<line>2</line>#{clef}")
          .sub("</attributes>", "#{more}</attributes>")
        score_from(text).guitar_page?
      end

      it "goes by the name or the sound of the part" do
        expect(guitar?("E4:4", name: "Classical Guitar")).to be(true)
        expect(guitar?("E4:4", name: "Chitarra classica")).to be(true)
        expect(guitar?("E4:4", sound: 25)).to be(true)
        expect(guitar?("E4:4")).to be(false)
      end

      it "knows a part that nobody named by its thumb" do
        expect(guitar?(thumb, name: "Part 1")).to be(true)
        expect(guitar?(["E5:1 G5:1 B5:1 E5:1", "G4:4"], name: "Part 1")).to be(false)
        # A violin has no E below its G.
        expect(guitar?(["E5:1 G5:1 B5:1 E5:1", "G3:4"], name: "Part 1")).to be(false)
      end

      it "leaves other instruments where they are" do
        ["Piano", "Violin", "Ukulele tenore", "Bass Guitar"].each { |name|
          expect(guitar?(thumb, name:)).to be(false), name
        }
      end

      it "leaves guitar music alone that says how it sounds, or can only be at its own pitch" do
        name = "Guitar"
        expect(guitar?(thumb, name:, clef: "<clef-octave-change>-1</clef-octave-change>")).to be(false)
        expect(guitar?(thumb, name:, more: "<transpose><octave-change>-1</octave-change></transpose>")).to be(false)
        expect(guitar?("E2:4", name:)).to be(false)
        expect(guitar?(thumb, name:, more: "<clef><sign>F</sign></clef>")).to be(false)
      end
    end
  end
end
