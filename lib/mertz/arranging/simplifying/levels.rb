# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Simplifying
      # The same tab for players of different levels: easy, main and full. Main is the fullest
      # that isn't too difficult, and there are fewer than three if some would come out alike.
      class Levels
        extend T::Sig

        # The most that each may be before rounding, on the scale of Grade#strain.
        MAIN = 4.5
        EASY = 2.5

        # The ceilings to try, from the hardest.
        CEILINGS = T.let([4, 3, 2, 1].freeze, T::Array[Integer])

        # How far apart the ceilings are for a main version that may be harder than MAIN.
        FINE = 0.25

        # The least of the tune that a version may keep.
        TUNE_KEPT = 0.9
        EASY_TUNE_KEPT = 0.85

        # The least of its notes that a version may have that is taken because the left hand gets a rest in it. One with
        # less isn't the same piece any more.
        NOTES_KEPT = 0.8

        # The share of the moments that a hand may get to too late. Of 137 graded pieces from Grade 6 to 8, 95 in 100 have
        # no more. A single one isn't worth what the whole piece would lose for it.
        MOST_HURRIED = 0.05

        # Two versions that are closer in difficulty aren't worth having both.
        APART = 0.5

        # highlights are measures that may be harder. Without any the high point is found. most is
        # how hard the main version may be, and keep_height leaves the tune in its octave. With placed somebody
        # chose the octave of each phrase with a view to all of them, and only a beginner's version changes that.
        # In 83 instrumental pieces the phrases that came down one by one made 1 in 5 of the changes of octave.
        # hardest is the ABRSM grade that the main version stays below, if the piece can bear it. slurs is whether quick
        # steps may be slurred.
        sig {
          params(
            full: Tabs::Tab,
            highlights: T.nilable(T::Array[T::Range[Integer]]),
            most: Float,
            hardest: Float,
            keep_height: T::Boolean,
            placed: T::Boolean,
            slurs: T::Boolean
          )
            .void
        }
        def initialize(
          full,
          highlights: nil,
          most: MAIN,
          hardest: WithinGrade::HARDEST,
          keep_height: false,
          placed: false,
          slurs: true
        )
          @full = T.let(slurs ? full : full.plucked, Tabs::Tab)
          @slurs = slurs
          @keep_height = keep_height
          @placed = placed
          @most = most
          @hardest = hardest
          @notebook = T.let(Notebook.new(@full, slurs:), Notebook)
          # What was simplified already, by how. The search for the main version comes back to the same ones.
          @versions = T.let({}, T::Hash[T::Array[T.untyped], Tabs::Tab])
          @highlights = T.let(
            highlights || [Climax.new(full).measures].compact,
            T::Array[T::Range[Integer]]
          )
        end

        # Name => tab, with main first.
        sig { returns(T::Hash[Symbol, Tabs::Tab]) }
        def call
          easy = easier.find { |tab| strain(tab) <= EASY && kept(tab) >= EASY_TUNE_KEPT }
          {
            main:,
            easy: (easy if easy && strain(easy) < strain(main) - APART),
            full: (@full if high? || strain(@full) > strain(main) + APART)
          }.compact
        end

        # The fullest that is easy enough, or as near as it gets, and within the grade if the piece can bear it.
        #
        # Slurs keep notes, and a few more notes can be what puts a version over the grade. The next one that is under it
        # may have lost its whole figure. So where much is gone, or it is still too hard, it also tries without them, and
        # takes the fuller one of those that aren't too hard.
        sig { returns(Tabs::Tab) }
        def main
          @main ||= T.let(
            [fullest, *(without_slurs if doubtful?(fullest))].max_by { |tab| [fits?(tab) ? 1 : 0, tab.spans.size] },
            T.nilable(Tabs::Tab)
          )
        end

        private

        # Whether a version is too hard, or has lost much of what the hands could do, in music with something to slur.
        sig { params(tab: Tabs::Tab).returns(T::Boolean) }
        def doubtful?(tab)
          return false unless @slurs

          top = simplified(@most - Allowance::HALF_LEVEL, highlights: @highlights)
          top.markings.slurs.any? && (!fits?(tab) || tab.spans.size < NOTES_KEPT * top.spans.size)
        end

        # Whether the hands can do it, and it is within the grade.
        sig { params(tab: Tabs::Tab).returns(T::Boolean) }
        def fits?(tab) = strain(tab) <= @most && within_grade.within?(tab)

        sig { returns(WithinGrade) }
        def within_grade
          @within_grade ||= T.let(
            WithinGrade.new(@full, most: @most, hardest: @hardest) { |ceiling, on_beats, least|
              simplified(ceiling, highlights: @highlights, on_beats:, least:, beginner: false)
            },
            T.nilable(WithinGrade)
          )
        end

        sig { returns(Tabs::Tab) }
        def without_slurs
          setting = {most: @most, hardest: @hardest, keep_height: @keep_height, placed: @placed}
          Levels.new(@full, highlights: @highlights, slurs: false, **setting).main
        end

        # The best with slurs, or without them if they aren't wanted.
        sig { returns(Tabs::Tab) }
        def fullest
          @fullest ||= T.let(
            begin
              found = high? || hurried? ? main_of(easier) : main_of([[@full], easier].lazy.flat_map(&:itself))
              rested(within_grade.within?(found) ? found : within_grade.call || found)
            end,
            T.nilable(Tabs::Tab)
          )
        end

        # A version whose left hand never has to take too many new grips in a row. If it can't be had from this one, one
        # that has less in it is better. The versions of Simplifier are like that already, so this is about the full one.
        sig { params(tab: Tabs::Tab).returns(Tabs::Tab) }
        def rested(tab)
          settled = Settling.new(tab, notebook: @notebook).call
          return settled unless Settling.needed?(settled)

          least = NOTES_KEPT * settled.spans.size
          easier.find { |other| main?(other) && other.spans.size >= least && !Settling.needed?(other) } || settled
        end

        # Whether too many moves in the full version come too soon, in music with a tune that is known. However easy the
        # rest is, a hand doesn't get there, and in the other versions what it has no time for is slurred or gone. Slurs don't
        # count here, since they may not get all of it.
        sig { returns(T::Boolean) }
        def hurried?
          return false if @full.markings.lead.empty?

          Guitar::Haste.in(@full.steps, clock: @full.clock).size > MOST_HURRIED * @full.steps.size
        end

        # Whether the full version spends too long high up the neck.
        sig { returns(T::Boolean) }
        def high? = Simplifier
          .new(
            @full,
            ceiling: T.must(CEILINGS.first),
            keep_height: @keep_height || @placed,
            notebook: @notebook
          )
          .high?

        # From the hardest, each made when somebody asks for it. Being playable matters more than a fuller high point.
        sig { returns(T::Enumerator::Lazy[Tabs::Tab]) }
        def easier
          @easier ||= T.let(
            simpler(@highlights).then { |tabs|
              @highlights.any? && tabs.none? { |tab| main?(tab) } ? simpler([]) : tabs
            },
            T.nilable(T::Enumerator::Lazy[Tabs::Tab])
          )
        end

        sig { params(highlights: T::Array[T::Range[Integer]]).returns(T::Enumerator::Lazy[Tabs::Tab]) }
        def simpler(highlights)
          [nil, *CEILINGS].lazy.filter_map { |ceiling|
            ceiling ? simplified(ceiling, highlights:) : first_under(highlights)
          }
        end

        # What a hard piece may have more than CEILINGS allow. The high point isn't held to a ceiling, and
        # so the whole can come out a little over it. Then a lower one is tried.
        sig { params(highlights: T::Array[T::Range[Integer]]).returns(T.nilable(Tabs::Tab)) }
        def first_under(highlights)
          top = @most - Allowance::HALF_LEVEL
          steps = ((top - T.must(CEILINGS[1])) / FINE).ceil
          found = (0...steps).bsearch { |step| main?(simplified(top - FINE * step, highlights:)) }
          simplified(top - FINE * found, highlights:) if found
        end

        # A version for a beginner may bring a phrase down whose octave was chosen.
        sig {
          params(
            ceiling: Numeric,
            highlights: T::Array[T::Range[Integer]],
            on_beats: T::Boolean,
            least: Integer,
            beginner: T::Boolean
          )
            .returns(Tabs::Tab)
        }
        def simplified(ceiling, highlights:, on_beats: false, least: 0, beginner: ceiling.to_f < Allowance::FREE)
          keep_height = @keep_height || (@placed && !beginner)
          how = {ceiling: ceiling.to_f, highlights:, keep_height:, on_beats:, least:}
          @versions[how.values] ||= Simplifier.new(@full, **how, notebook: @notebook).call
        end

        # The fullest that is easy enough, or else the easiest that keeps the tune, or the one that
        # keeps the most of it.
        sig { params(tabs: T::Enumerator::Lazy[Tabs::Tab]).returns(Tabs::Tab) }
        def main_of(tabs)
          found = tabs.find { |tab| main?(tab) }
          return found if found

          whole = tabs.select { |tab| kept(tab) >= TUNE_KEPT }.to_a
          whole.min_by { |tab| strain(tab) } || T.must(tabs.max_by { |tab| kept(tab) })
        end

        sig { params(tab: Tabs::Tab).returns(T::Boolean) }
        def main?(tab) = strain(tab) <= @most && kept(tab) >= TUNE_KEPT

        sig { params(tab: Tabs::Tab).returns(Float) }
        def strain(tab) = tab.grade.strain

        # The share of the tune that is left, going by the top notes if nothing is marked.
        sig { params(tab: Tabs::Tab).returns(Float) }
        def kept(tab)
          whole = @full.markings.lead.size
          whole.zero? ? tab.steps.size.fdiv(@full.steps.size) : tab.markings.lead.size.fdiv(whole)
        end
      end
    end
  end
end
