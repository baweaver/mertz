# typed: false
# frozen_string_literal: true

module Mertz
  module Theory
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
  end
end
