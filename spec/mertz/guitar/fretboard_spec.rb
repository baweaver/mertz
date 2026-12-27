# typed: false
# frozen_string_literal: true

module Mertz
  module Guitar
    RSpec.describe Fretboard do
      it "fits open chords under one hand" do
        ["E2 B2 E3 G#3 B3 E4", "F2 C3 F3 A3 C4 F4", "C3 E3 G3 C4 E4"].each { |notes|
          expect(board).to be_playable(midis(notes))
        }
      end

      it "rejects what no hand can hold" do
        ["E2 F2", "F2 C5", "E2 A2 D3 G3 B3 E4 G4"].each { |notes|
          expect(board).not_to be_playable(midis(notes))
        }
      end

      ["", "m", "7", "m7b5", "dim7", "maj7"].each do |type|
        it "voices every #{type.empty? ? "major" : type} chord with its own notes" do
          %w[C C# D Eb E F F# G Ab A Bb B].each do |root|
            voicings = board.voicings(chord(root + type), limit: 10)
            expect(voicings).not_to be_empty
            voicings.each do |voicing|
              sounding = voicing
                .shape
                .places
                .map { |_, string, fret|
                  board.open_strings[string] + fret
                }
                .sort
              expect(voicing.midis).to eq(sounding)
              expect(voicing.midis.first % 12).to eq(voicing.chord.bass_pc)
              expect(voicing.midis.map { |midi| midi % 12 } - voicing.chord.pitch_classes).to be_empty
              expect(voicing.shape.reach).to be <= 1
            end
          end
        end
      end

      it "ranks full, easy shapes first" do
        first = -> (name) { board.voicings(chord(name)).first.shape.to_s }
        expect(%w[C G7 Am Dm E].map(&first)).to eq(%w[x3x010 3x0x01 x02x10 xx0231 0xx100])
      end

      it "lets the fifth go before the third or the seventh" do
        missing = board.voicings(chord("G7"), limit: 40).flat_map(&:missing).tally
        expect(missing.keys).to include(:fifth)
        expect(missing.fetch(:fifth)).to be > missing.fetch(:seventh, 0)
      end

      it "keeps the melody on top and the bass below" do
        found = board.voicings(chord("Am"), melody: Theory::Pitch.parse("E4"), bass: Theory::Pitch.parse("A2"))
        expect(found.map { |voicing| voicing.midis.minmax }).to all(eq(midis("A2 E4")))
      end

      it "reads shapes" do
        expect(board.parse_shape("x32010").to_s).to eq("x32010")
        expect { board.parse_shape("x3201") }.to raise_error(Error, /six strings/)
        expect { board.parse_shape("1-x-x-x-x-12") }.to raise_error(Error, /one hand/)
      end
    end
  end
end
