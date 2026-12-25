# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    # About which ABRSM grade a piece would be. It is an estimate, fitted to pieces that five
    # systems grade: ABRSM, Trinity, the Royal Conservatory of Music, the New Zealand Music
    # Examinations Board and This Is Classical Guitar. On pieces they share, they agree to
    # within half a grade on average. Tested on books that the fit hasn't seen, this misses by
    # 0.76 grades.
    #
    # What says the most about a grade is how much there is to learn. A measure that comes
    # back is learned already, so only different ones count. After that come notes from
    # outside the key, and keys with many sharps or flats. The difficulty adds a little.
    module Abrsm
      extend T::Sig

      BASE = -9.304
      PER_MATERIAL = 2.273
      PER_STRAIN = 0.283
      PER_ACCIDENTAL = 5.215
      PER_SHARP = 0.309

      # Semitones above C of the notes with no sharps or flats.
      MAJOR = T.let([0, 2, 4, 5, 7, 9, 11].freeze, T::Array[Integer])
      GRADES = T.let(1..8, T::Range[Integer])

      # Up to this fret the neck is free. Going past it is worth a remark.
      HIGHEST = 12

      # On a scale that goes past Grade 8.
      sig { params(tab: Tab).returns(Float) }
      def self.estimate(tab)
        learning = PER_MATERIAL * Math.log(material(tab)) + PER_STRAIN * tab.grade.strain
        BASE + learning + PER_ACCIDENTAL * accidentals(tab) + PER_SHARP * tab.key.abs
      end

      # The share of the notes that aren't in the key signature.
      sig { params(tab: Tab).returns(Float) }
      def self.accidentals(tab)
        scale = MAJOR.map { |degree| (degree + Arranging::FIFTHS_IN_SEMITONE * tab.key) % OCTAVE }
        pitches = tab.steps.flat_map { |step| step.shape.pitches }
        pitches.count { |pitch| !scale.include?(pitch % OCTAVE) }.fdiv(pitches.size)
      end

      # How many notes there are in measures that are different from all those before them.
      sig { params(tab: Tab).returns(Integer) }
      def self.material(tab)
        measures = tab.steps.group_by { |step| tab.measure_at(step.tick) }
        figures = measures.map { |measure, steps|
          steps.map { |step| [step.tick - measure.start, step.shape.pitches.sort] }
        }
        figures.uniq.sum { |figure| figure.sum { |_, pitches| pitches.size } }
      end

      # Such as "about ABRSM Grade 5" or "past ABRSM Grade 8".
      sig { params(tab: Tab).returns(String) }
      def self.name(tab)
        grade = estimate(tab).round
        return "past ABRSM Grade #{GRADES.end}" if grade > GRADES.end

        "about ABRSM Grade #{[grade, GRADES.begin].max}"
      end
    end
  end
end
