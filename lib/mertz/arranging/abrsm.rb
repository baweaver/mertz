# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    # About which ABRSM grade a tab would be. It is an estimate, fitted to ten pieces that
    # ABRSM's guitar syllabus grades itself: tested on each without its grade, it missed by
    # 1.4 grades on average. It says nothing about length, which also counts.
    module Abrsm
      extend T::Sig

      BASE = 0.974
      PER_FRET = 0.228
      PER_STRAIN = 0.702

      # Up to here the neck is free, and going higher counts no more.
      HIGHEST = 12

      # The share of the measures that count. A few high notes don't make a piece harder.
      MOST = 0.95
      GRADES = T.let(1..8, T::Range[Integer])

      # On a scale that goes past Grade 8.
      sig { params(tab: Tab).returns(Float) }
      def self.estimate(tab) = BASE + PER_FRET * usual_fret(tab) + PER_STRAIN * tab.grade.strain

      # The highest fret, apart from the measures that go highest.
      sig { params(tab: Tab).returns(Integer) }
      def self.usual_fret(tab)
        steps = tab.steps.group_by { |step| tab.measure_at(step.tick) }
        highest = tab.measures.map { |measure|
          steps.fetch(measure, []).flat_map { |step| step.shape.frets }.max || 0
        }
        [T.must(highest.sort[((highest.size - 1) * MOST).round]), HIGHEST].min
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
