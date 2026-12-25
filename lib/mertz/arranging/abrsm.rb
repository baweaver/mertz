# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    # About which ABRSM grade a piece would be. It is an estimate, fitted to 54 pieces that
    # ABRSM's guitar syllabus grades: tested on each without its grade, it missed by 0.9
    # grades on average.
    #
    # What says the most about a grade is how much there is to learn. A measure that comes
    # back is learned already, so only different ones count. Difficulty says less, and how
    # high a piece goes adds nothing.
    module Abrsm
      extend T::Sig

      BASE = -8.845
      PER_MATERIAL = 2.465
      PER_STRAIN = 0.173
      GRADES = T.let(1..8, T::Range[Integer])

      # Up to this fret the neck is free. Going past it is worth a remark.
      HIGHEST = 12

      # On a scale that goes past Grade 8.
      sig { params(tab: Tab).returns(Float) }
      def self.estimate(tab)
        BASE + PER_MATERIAL * Math.log(material(tab)) + PER_STRAIN * tab.grade.strain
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
