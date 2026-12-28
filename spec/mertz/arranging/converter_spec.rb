# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    RSpec.describe Converter do
      Guitar::Fretboard::TUNINGS.each do |name, tuning|
        it "writes pitches that agree with string and fret in #{name} tuning" do
          notes = tuning.each_with_index.map { |pitch, index|
            [index * 48, index * 48 + 48, pitch + index]
          }
          tab = tab_of(notes, tuning: name)
          expect(read_back(tab).notes.map(&:midi).sort).to eq(notes.map(&:last).sort)

          document = REXML::Document.new(tab.musicxml)
          expect(
            document.get_elements("//note[pitch]").map { |note|
              note.elements["notations/technical/string"]
            }
          )
            .to(
              all(be_truthy)
            )
          written = document.get_elements("//staff-tuning").map { |line|
            "#{line.elements["tuning-step"].text}#{"#" if line.elements["tuning-alter"]}"
          }
          expect(written).to eq(tuning.map { |pitch| Theory::Semitones.note_name(pitch)[0..-2] })
        end
      end

      it "takes pinned measures and corrected notes" do
        tab = tab_of(
          [[0, 48, 50], [48, 96, 50], [192, 240, 67]],
          pins: {2 => 8},
          fixes: [Fix.new(measure: 1, from: "D3", to: "D#3", skip: 1)]
        )
        expect(tab.steps.flat_map { |step| step.shape.pitches }).to eq([50, 51, 67])
        expect(tab.steps.last.shape.frets).to eq([8])
      end

      it "keeps every octave when it is told to" do
        leap = [[0, 12, 41], [12, 24, 82], [24, 36, 41]]
        played = [true, false].map { |octaves|
          tab_of(leap, octaves:).steps.flat_map { |step| step.shape.pitches }
        }
        expect(played.first).not_to eq([41, 82, 41])
        expect(played.last).to eq([41, 82, 41])
      end

      it "moves the barlines for a pickup" do
        tab = tab_of([[0, 48, 64], [48, 240, 65]], pickup: 1)
        expect(tab.measures.map { |measure| [measure.number, measure.start, measure.stop] }).to(
          eq([[0, 0, 48], [1, 48, 240]])
        )
        expect(printed_measures(tab)).to eq([[0, true], [1, false]])
      end

      it "says when a capo or a pickup can't be" do
        notes = [[0, 48, 64]]
        [-2, 19, 25].each { |capo| expect { tab_of(notes, capo:) }.to raise_error(Error, /capo/) }
        [-1, 100].each { |pickup| expect { tab_of(notes, pickup:) }.to raise_error(Error, /from 0 to 4 quarter/) }
        expect(tab_of(notes, capo: 7).result.capo).to eq(7)
      end

      it "refuses a tuning it can't read" do
        expect { tab_of([[0, 48, 60]], tuning: "banjo") }.to raise_error(Error)
      end
    end
  end
end
