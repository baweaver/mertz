# typed: false
# frozen_string_literal: true

module Mertz
  module Voices
    RSpec.describe Refrain do
      let(:measures) { Songs::Measure.count([[0, 4, 4]], finish: 8 * 192) }
      let(:idea) { [[0, 48, 67], [48, 72, 71], [72, 96, 69], [96, 192, 72]] }
      let(:chords) { Array.new(8) { |bar| [48, 55].map { |pitch| [bar * 192, bar * 192 + 96, pitch] } }.flatten(1) }
      let(:tune) {
        Array
          .new(8) { |bar| idea.map { |start, stop, pitch| [start + bar * 192, stop + bar * 192, pitch] } }
          .flatten(1)
      }

      def found(notes, bonus: {})
        notes = notes.sort
        worth = notes.map { |note| bonus.fetch(note, 0.0) }
        described_class.new(notes, measures:, bonus: worth).places.map { |index| notes[index] }
      end

      it "leaves a tune alone that already comes back" do
        expect(found(tune + chords)).to(eq(tune))
      end

      it "leaves out a note that only one measure has, though it was louder" do
        stray = [3 * 192 + 60, 3 * 192 + 72, 70]
        plain = LeadVoice.new(
          (tune + chords + [stray]).sort,
          measures:,
          bonus: (tune + chords + [stray]).sort.map { |note| note == stray ? 4.0 : 0.0 }
        )
        expect(plain.call).to(include(stray))
        expect(found(tune + chords + [stray], bonus: {stray => 4.0})).to(eq(tune))
      end

      it "only takes notes that are there" do
        gone = tune.reject { |start, _, _| start == 5 * 192 + 72 }
        expect(found(gone + chords)).to(eq(gone))
      end
    end
  end
end
