# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Simplifying
      # A version of a hard tab that is no harder than ABRSM's Grade 8, or a lower one that a caller asks for, if the piece can bear it.
      #
      # What makes a grade is how much there is to learn, and there are two ways to have less of it. One takes notes
      # from the hardest measures, and then from the chords of all of them: what is doubled first, and in the end all but
      # one note where the accompaniment moves on. A running accompaniment is known by its rhythm, and one more note in a
      # chord is one more finger to learn. The other has the accompaniment play on the beats all through, so that every
      # measure goes the way its neighbors go. That takes the running notes, and so it comes last. A version that has lost its tune, or the bass that it stood on,
      # isn't the piece any more, and then it is better a little harder.
      class WithinGrade
        extend T::Sig

        # From here on a tab would be rounded to more than Grade 8. A caller may set it lower, such as 7.5 for Grade 7.
        HARDEST = T.let(Grading::Abrsm::GRADES.end + 0.5, Float)

        # What stays free for the finish: notes that ring on made one piece harder by 0.04.
        FINISH = 0.05

        # How far apart the ceilings for the hands are, and the lowest.
        FINE = 0.1
        LOWEST = 1.0

        # What every measure sheds, one step after the other. Then all is gone but the tune, the bass, the voices and one note
        # where nothing else is struck.
        THINNER = T.let((Shedding::DOUBLINGS..Shedding::INNER).to_a.freeze, T::Array[Integer])

        # The share of the tune, and of the beats with a bass, that make it the same piece.
        TUNE_KEPT = 0.9
        BASS_KEPT = 0.8

        # The share of the moments off the beats. An accompaniment that has lost more has holes in it, and one that only
        # plays on the beats is better.
        FIGURE_KEPT = 0.8

        # Anything lower at the bottom of a chord is a bass.
        BASS_BELOW = T.let(Guitar::OPEN_G, Integer)

        # most is what the hands may have to do, and simplify makes a version for a ceiling, with
        # an accompaniment on the beats or wherever it was, and with what every measure sheds at least. The version stays
        # below the grade hardest.
        sig {
          params(
            full: Tabs::Tab,
            most: Float,
            hardest: Float,
            simplify: T.proc.params(ceiling: Float, on_beats: T::Boolean, least: Integer).returns(Tabs::Tab)
          )
            .void
        }
        def initialize(full, most:, hardest: HARDEST, &simplify)
          @full = full
          @hardest = hardest
          @top = T.let(most - Allowance::HALF_LEVEL, Float)
          @simplify = simplify
          @grades = T.let({}.compare_by_identity, T::Hash[Tabs::Tab, Float])
        end

        # The fullest that is within the grade, or else the one that comes nearest to it. Nil if none is the piece.
        sig { returns(T.nilable(Tabs::Tab)) }
        def call
          loose = same_pieces(versions)
          whole = whole_in(loose) || thinned
          return whole if whole

          thinnest = same_pieces(versions(least: Shedding::INNER))
          whole_in(thinnest) ||
            best_of(
              [*loose, *thinnest.select { |tab| within?(tab) }],
              on_beats: same_pieces(versions(on_beats: true))
            )
        end

        sig { params(tab: Tabs::Tab).returns(T::Boolean) }
        def within?(tab) = grade_of(tab) < @hardest - FINISH

        private

        # The fullest within the grade that has less in all of its chords, but the same rhythm.
        sig { returns(T.nilable(Tabs::Tab)) }
        def thinned
          tabs = THINNER.lazy.map { |least| @simplify.call(@top, false, least) }
          tabs.find { |tab| same_piece?(tab) && whole?(tab) }
        end

        sig { params(tabs: T::Array[Tabs::Tab]).returns(T.nilable(Tabs::Tab)) }
        def whole_in(tabs) = tabs.find { |tab| whole?(tab) }

        # Whether it is within the grade, has its rhythm, and gives the left hand a rest.
        sig { params(tab: Tabs::Tab).returns(T::Boolean) }
        def whole?(tab) = within?(tab) && !holes?(tab) && !Settling.needed?(tab)

        # Where none is whole. A rest for the hand comes before the rhythm.
        sig { params(running: T::Array[Tabs::Tab], on_beats: T::Array[Tabs::Tab]).returns(T.nilable(Tabs::Tab)) }
        def best_of(running, on_beats:)
          same = [*running, *on_beats]
          within = same.select { |tab| within?(tab) }
          within = rather(within) { |tab| !Settling.needed?(tab) }
          within = rather(within) { |tab| on_beats.include?(tab) || !holes?(tab) }
          within.max_by { |tab| notes_in(tab) } || same.min_by { |tab| grade_of(tab) }
        end

        sig { params(tabs: T::Array[Tabs::Tab]).returns(T::Array[Tabs::Tab]) }
        def same_pieces(tabs) = tabs.select { |tab| same_piece?(tab) }

        # Those that pass a test, or all of them if none does.
        sig {
          params(tabs: T::Array[Tabs::Tab], test: T.proc.params(tab: Tabs::Tab).returns(T::Boolean)).returns(
            T::Array[Tabs::Tab]
          )
        }
        def rather(tabs, &test) = tabs.select(&test).then { |passing| passing.empty? ? tabs : passing }

        # As much as the hands can do, and the most of that which is within the grade.
        sig { params(on_beats: T::Boolean, least: Integer).returns(T::Array[Tabs::Tab]) }
        def versions(on_beats: false, least: 0)
          tabs = T.let({}, T::Hash[Float, Tabs::Tab])
          make = -> (ceiling) { tabs[ceiling] ||= @simplify.call(ceiling, on_beats, least) }
          whole = make.call(@top)
          return [whole] if within?(whole)

          ceilings = (0..((@top - LOWEST) / FINE).floor).map { |step| @top - FINE * step }
          # Where the lowest is too hard, so are the others, and the search for one takes a minute in a long piece.
          lowest = ceilings.last
          return [whole] unless lowest && within?(make.call(lowest))

          found = ceilings.bsearch { |ceiling| within?(make.call(ceiling)) }
          [whole, *(tabs[found] if found)]
        end

        sig { params(tab: Tabs::Tab).returns(Float) }
        def grade_of(tab) = @grades[tab] ||= Grading::Abrsm.estimate(tab)

        sig { params(tab: Tabs::Tab).returns(Integer) }
        def notes_in(tab) = tab.steps.sum { |step| step.ends.size }

        sig { params(tab: Tabs::Tab).returns(T::Boolean) }
        def same_piece?(tab)
          tune = @full.markings.lead.size
          bass = beats_with_bass(@full)
          tab.markings.lead.size >= TUNE_KEPT * tune && beats_with_bass(tab) >= BASS_KEPT * bass
        end

        # Whether much of what was off the beats is gone.
        sig { params(tab: Tabs::Tab).returns(T::Boolean) }
        def holes?(tab) = off_beats(tab) < FIGURE_KEPT * off_beats(@full)

        sig { params(tab: Tabs::Tab).returns(Integer) }
        def off_beats(tab) = tab.steps.count { |step| !tab.measure_at(step.tick).on_beat?(step.tick) }

        sig { params(tab: Tabs::Tab).returns(Integer) }
        def beats_with_bass(tab)
          tab.steps.count { |step|
            tab.measure_at(step.tick).on_beat?(step.tick) && T.must(step.ends.keys.min) < BASS_BELOW
          }
        end
      end
    end
  end
end
