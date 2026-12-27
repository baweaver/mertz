# typed: false
# frozen_string_literal: true

module Mertz
  module Theory
    RSpec.describe Chord do
      it "spells in thirds" do
        {
          "F#m7b5" => "F# A C E",
          "Bb7" => "Bb D F Ab",
          "Bdim7" => "B D F Ab",
          "Em7" => "E G B D"
        }.each do |name, notes|
          expect(chord(name).tones.map { |tone| Fifths.spell(tone.fifths) }.join(" ")).to eq(notes)
        end
      end

      it "reads and writes the same symbol" do
        %w[C G7/B F#m7b5/A Ebmaj7 Dsus4 Am6].each { |name| expect(chord(name).to_s).to eq(name) }
        expect { chord("H7") }.to raise_error(Error)
        expect { chord("Cblah") }.to raise_error(Error)
      end

      it "names a set of notes" do
        expect(Chord.identify([0, 4, 9], bass: 0).to_s).to eq("Am/C")
        expect(Chord.identify([0, 1, 2])).to be_nil
      end

      {
        "Cm7" => [:minor_seventh, :min7, "m7", :minor7],
        "C7" => [:dominant_seventh, :dom7, "7"],
        "Cdim7" => %i[dim7 diminished_7th],
        "Caug7" => [:aug7],
        "Cm7b5" => [:half_diminished_seventh],
        "Cmaj7" => %i[major_seventh M7],
        "C5" => [:power],
        "C" => %i[major maj]
      }.each do |symbol, names|
        it "knows #{symbol} as #{names.join(", ")}" do
          expect(names.map { |name| Chord["C", name].to_s }).to all(eq(symbol))
        end
      end

      it "knows which tones define a chord" do
        defining = -> (name) { chord(name).tones.select(&:essential?).map(&:role) }
        expect(defining["G7"]).to eq(%i[third seventh])
        expect(defining["Dsus4"]).to eq(%i[fourth])
        altered = %w[C Cdim Caug].map { |name| chord(name).tones.any?(&:altered_fifth?) }
        expect(altered).to eq([false, true, true])
      end

      it "refuses a type it doesn't know" do
        expect { Chord["C", :nonsense] }.to raise_error(Error, /nonsense/)
      end
    end
  end
end
