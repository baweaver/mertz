# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    # About which ABRSM grade a tab would be. It is an estimate, fitted to ten pieces that
    # ABRSM's guitar syllabus grades itself: tested on each without its grade, it missed by
    # a bit more than one grade on average. It says nothing about length, which also counts.
    module Abrsm
      extend T::Sig

      BASE = 0.831
      PER_FRET = 0.286
      PER_STRAIN = 0.568
      GRADES = T.let(1..8, T::Range[Integer])

      # On a scale that goes past Grade 8.
      sig { params(tab: Tab).returns(Float) }
      def self.estimate(tab)
        highest = tab.steps.flat_map { |step| step.shape.frets }.max || 0
        BASE + PER_FRET * highest + PER_STRAIN * tab.grade.strain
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
