# typed: strict
# frozen_string_literal: true

module Mertz
  module Harmonizing
    # What to keep from a chord too big for the guitar, and why the rest went.
    # dropped pairs each note with a reason.
    class Thinned < T::Struct
      const :chord, Theory::Chord
      const :shape, Guitar::Shape
      const :kept, T::Array[Integer]
      const :dropped, T::Array[[Integer, String]]
    end

    # Drops notes in the order they are least missed, until one hand can hold the rest.
    # The outer notes stay, since they carry the melody and the bass.
    module Thinner
      extend T::Sig
      include Kernel

      # Four fingers of the right hand, one note each.
      MOST_NOTES = 4

      # What a root in the bass is worth, next to a note in common.
      RIGHT_BASS = 0.5

      # How much each kind of note would be missed.
      DOUBLED = 0
      FIFTH = 1
      ROOT = 2
      STRANGER = 3
      DEFINING = 4

      module_function

      T::Sig::WithoutRuntime.sig {
        params(midis: T::Array[Integer], fretboard: Guitar::Fretboard, most: Integer).returns(Thinned)
      }
      def thin(midis, fretboard: Guitar::Fretboard.new, most: MOST_NOTES)
        kept = midis.uniq.sort
        chord = guess(kept)
        dropped = T.let([], T::Array[[Integer, String]])
        until kept.size <= most && fretboard.playable?(kept)
          inner = kept[1..-2] || []
          if inner.empty?
            low, high = kept.map { |midi| Theory::Pitch.at(midi) }
            raise Error, "The outer notes #{low} and #{high} can't be held together"
          end

          note = T.must(inner.min_by { |midi| worth(midi, kept:, chord:).first })
          dropped << [note, worth(note, kept:, chord:).last]
          kept -= [note]
        end

        Thinned.new(chord:, shape: T.must(fretboard.grips(kept).first), kept:, dropped:)
      end

      # How much a note would be missed, and what it is.
      T::Sig::WithoutRuntime.sig {
        params(midi: Integer, kept: T::Array[Integer], chord: Theory::Chord).returns([Integer, String])
      }
      def worth(midi, kept:, chord:)
        role = chord.tone(midi % OCTAVE)&.role
        if kept.count { |other| other % OCTAVE == midi % OCTAVE } > 1
          return [DOUBLED, "doubles another #{role || "note"}"]
        end

        case role
        when :fifth
          [FIFTH, "the fifth"]
        when :root
          [ROOT, "the root"]
        when nil
          [STRANGER, "not in the chord"]
        else
          [DEFINING, "the #{role}"]
        end
      end

      # The chord with exactly these notes, or else the one that shares most of them.
      T::Sig::WithoutRuntime.sig { params(midis: T::Array[Integer]).returns(Theory::Chord) }
      def guess(midis)
        present = midis.map { |midi| midi % OCTAVE }.uniq
        bass = T.must(midis.first) % OCTAVE
        exact = Theory::Chord.identify(present, bass:)
        return exact if exact

        closest = ChordFinder::TEMPLATES.max_by do |template|
          shared = (template.pitch_classes & present).size
          different = (template.pitch_classes - present).size +
            (present - template.pitch_classes).size
          2 * shared - different + (template.root_pc == bass ? RIGHT_BASS : 0)
        end

        template = T.must(closest)
        Theory::Chord.build(root: Theory::Fifths.nearest(template.root_pc), quality: template.quality)
      end
    end
  end
end
