# typed: false
# frozen_string_literal: true

module Mertz
  RSpec.describe Pitch do
    it "keeps its spelling across the octave line" do
      expect(%w[Cb4 B#3 D2].map { |name| Pitch.parse(name).midi }).to eq([59, 60, 38])
      expect(%w[Cb4 B#3 F#3].map { |name| Pitch.parse(name).to_s }).to eq(%w[Cb4 B#3 F#3])
    end

    it "moves by named intervals and by semitones" do
      expect((Pitch.parse("C4") + :octave).to_s).to eq("C5")
      expect((Pitch.parse("C5") + :major_third).to_s).to eq("E5")
      expect((Pitch.parse("C4") - :minor_third).to_s).to eq("A3")
      expect((Pitch.parse("C4") - 1).to_s).to eq("B3")
    end
  end

  RSpec.describe PitchClass do
    it "spells what an interval says" do
      expect((PitchClass["C"] + :minor_third).to_s).to eq("Eb")
      expect((PitchClass["C"] + :augmented_fourth).to_s).to eq("F#")
      expect((PitchClass["C"] + :diminished_fifth).to_s).to eq("Gb")
      expect((PitchClass["Eb"] - :minor_third).to_s).to eq("C")
      expect((PitchClass["B"] + 1).to_s).to eq("C")
      expect { PitchClass["C"] + :wrong }.to raise_error(Error, /interval/)
    end

    it "tells one sound from one spelling" do
      expect(PitchClass["F#"]).to be_enharmonic("Gb")
      expect(PitchClass["F#"]).not_to eq(PitchClass["Gb"])
      expect(%w[F# Gb C].map { |name| PitchClass[name].enharmonic.to_s }).to eq(%w[Gb F# C])
    end
  end

  RSpec.describe Scale do
    def spell(scale) = scale.notes.join(" ")

    it "spells flat keys with flats and sharp keys with sharps" do
      expect(spell(Scale["Ab"])).to eq("Ab Bb C Db Eb F G")
      expect(spell(Scale["F#"])).to eq("F# G# A# B C# D# E#")
      expect(spell(Scale["C", :dorian])).to eq("C D Eb F G A Bb")
    end

    it "has three different minor scales" do
      expect(spell(Scale["A", :minor])).to eq("A B C D E F G")
      expect(spell(Scale["A", :harmonic_minor])).to eq("A B C D E F G#")
      expect(spell(Scale["A", :melodic_minor])).to eq("A B C D E F# G#")
    end

    it "finds the mode that shares a major scale's notes" do
      expect(spell(Scale["C"].mode(:dorian))).to eq("D E F G A B C")
      expect { Scale["A", :minor].mode(:dorian) }.to raise_error(Error)
      expect { Scale["C"].mode(:nonsense) }.to raise_error(Error)
    end

    it "builds the chord on each degree" do
      expect(Scale["C"].chords.map(&:to_s)).to eq(%w[C Dm Em F G Am Bdim])
      expect(Scale["C"].chords(size: 4).map(&:to_s)).to eq(%w[Cmaj7 Dm7 Em7 Fmaj7 G7 Am7 Bm7b5])
      expect(Scale["A", :harmonic_minor].chords.map(&:to_s)).to eq(%w[Am Bdim Caug Dm E F G#dim])
    end
  end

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
