# typed: strict
# frozen_string_literal: true

module Mertz
  module Grading
    # About which ABRSM grade a piece would be. It is an estimate, fitted to pieces that five
    # systems grade: ABRSM, Trinity, the Royal Conservatory of Music, the New Zealand Music
    # Examinations Board and This Is Classical Guitar. Tested on books that the fit hasn't seen,
    # this misses by 0.71 grades on average.
    #
    # What says the most about a grade is how much there is to learn, as Learning counts it.
    # After that come notes from outside the key, and keys with many sharps or flats. The
    # difficulty adds a little.
    module Abrsm
      extend T::Sig

      # Per note to learn, on a logarithmic scale: twice as many always add the same.
      BASE = -8.225
      PER_NOTE = 2.35
      PER_STRAIN = 0.369
      PER_ACCIDENTAL = 1.926
      PER_SHARP = 0.193

      # From this grade on, the estimate rises more and more slowly. A long piece for a concert
      # isn't many grades above a diploma. GIVE is how far up it gets before that shows.
      BEND = 7.0
      GIVE = 3.0

      # Semitones above C of the notes with no sharps or flats.
      MAJOR = T.let([0, 2, 4, 5, 7, 9, 11].freeze, T::Array[Integer])
      GRADES = T.let(1..8, T::Range[Integer])

      # Up to this fret the neck is free. Going past it is worth a remark.
      HIGHEST = 12

      # On a scale that goes past Grade 8. ABRSM's first diploma, ARSM, is about 9 and the second,
      # LRSM, about 10.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(Float) }
      def self.estimate(tab)
        learning = PER_NOTE * Math.log(Learning.new(tab).notes) + PER_STRAIN * tab.grade.strain
        bent(BASE + learning + PER_ACCIDENTAL * accidentals(tab) + PER_SHARP * tab.key.abs)
      end

      T::Sig::WithoutRuntime.sig { params(grade: Float).returns(Float) }
      def self.bent(grade)
        grade <= BEND ? grade : BEND + GIVE * Math.log(1 + (grade - BEND) / GIVE)
      end

      # What a grade is before it is bent.
      T::Sig::WithoutRuntime.sig { params(grade: Float).returns(Float) }
      def self.unbent(grade)
        grade <= BEND ? grade : BEND + GIVE * (Math.exp((grade - BEND) / GIVE) - 1)
      end

      # The share of the notes that aren't in the key signature.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(Float) }
      def self.accidentals(tab)
        scale = MAJOR.map { |degree| (degree + Theory::Semitones::FIFTHS_IN_SEMITONE * tab.key) % OCTAVE }
        pitches = tab.steps.flat_map { |step| step.shape.pitches }
        pitches.count { |pitch| !scale.include?(pitch % OCTAVE) }.fdiv(pitches.size)
      end

      # Such as "about ABRSM Grade 5" or "past ABRSM Grade 8".
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(String) }
      def self.name(tab)
        grade = estimate(tab).round
        return "past ABRSM Grade #{GRADES.end}" if grade > GRADES.end

        "about ABRSM Grade #{[grade, GRADES.begin].max}"
      end
    end
  end
end
