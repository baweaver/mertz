# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    # About which ABRSM grade a piece would be. It is an estimate, fitted to pieces that five
    # systems grade: ABRSM, Trinity, the Royal Conservatory of Music, the New Zealand Music
    # Examinations Board and This Is Classical Guitar. On pieces they share, they agree to
    # within half a grade on average. Tested on books that the fit hasn't seen, this misses by
    # 0.77 grades.
    #
    # What says the most about a grade is how much there is to learn, as Learning counts it.
    # After that come notes from outside the key, and keys with many sharps or flats. The
    # difficulty adds a little.
    module Abrsm
      extend T::Sig

      # Per note to learn, on a logarithmic scale: twice as many always add the same.
      BASE = -8.192
      PER_NOTE = 2.359
      PER_STRAIN = 0.268
      PER_ACCIDENTAL = 3.749
      PER_SHARP = 0.283

      # Semitones above C of the notes with no sharps or flats.
      MAJOR = T.let([0, 2, 4, 5, 7, 9, 11].freeze, T::Array[Integer])
      GRADES = T.let(1..8, T::Range[Integer])

      # Up to this fret the neck is free. Going past it is worth a remark.
      HIGHEST = 12

      # On a scale that goes past Grade 8.
      sig { params(tab: Tab).returns(Float) }
      def self.estimate(tab)
        learning = PER_NOTE * Math.log(Learning.new(tab).notes) + PER_STRAIN * tab.grade.strain
        BASE + learning + PER_ACCIDENTAL * accidentals(tab) + PER_SHARP * tab.key.abs
      end

      # The share of the notes that aren't in the key signature.
      sig { params(tab: Tab).returns(Float) }
      def self.accidentals(tab)
        scale = MAJOR.map { |degree| (degree + Arranging::FIFTHS_IN_SEMITONE * tab.key) % OCTAVE }
        pitches = tab.steps.flat_map { |step| step.shape.pitches }
        pitches.count { |pitch| !scale.include?(pitch % OCTAVE) }.fdiv(pitches.size)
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
