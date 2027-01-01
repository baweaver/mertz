# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Simplifying
      # A version of a hard tab that stays below a grade that most players get to, if the piece can bear it.
      #
      # What makes a grade is how much there is to learn, and there are several ways to have less of it. An accompaniment
      # is known by its rhythm, so first it keeps that. The hardest measures lose some notes, then the chords of all of
      # them, and then the tune and the accompaniment take turns. That may be a little harder than the rest. If it is
      # still too hard, the accompaniment only plays on the eighth notes, and in the end on the beats. A version that has
      # lost its tune, or the bass that it stood on, isn't the piece any more, and then it is better harder.
      class WithinGrade
        extend T::Sig

        # The ABRSM grade that a version stays below. An arrangement that its player called nearly perfect is at 5.5, and
        # at Grade 8 a piece turns into work.
        HARDEST = 7.0

        # How much harder it may be with its own rhythm. It is still rounded to Grade 7.
        RHYTHM = 0.5

        # What stays free for the finish: notes that ring on made one piece harder by 0.04.
        FINISH = 0.05

        # How far apart the ceilings for the hands are, and the lowest.
        FINE = 0.25
        LOWEST = 1.0

        # The share of the tune, and of the strong beats with a bass, that make it the same piece.
        TUNE_KEPT = 0.9
        BASS_KEPT = 0.8

        # The share of the tune that a lower ceiling may cost. Under it the piece stays harder.
        TUNE_EASED = 0.99

        # The share of the moments off the beats, for each pace. A running accompaniment that has lost more has holes in it.
        # Where six notes go to a beat, one in five is left on the eighths. Plain triplets have none there, and may as well play
        # on the beats.
        FIGURE_KEPT = T.let({written: 0.8, eighths: 0.15, beats: 0.0}.freeze, T::Hash[Symbol, Float])

        # Anything lower at the bottom of a chord is a bass.
        BASS_BELOW = T.let(Guitar::OPEN_G, Integer)

        # Tune and accompaniment in turns, with one note besides the bass in a chord.
        IN_TURNS = T.let({least: Shedding::CROWDED, apart: true}.freeze, T::Hash[Symbol, T.untyped])

        # Those that give up the rhythm. Of ways in the same line the fuller one is better. Where chords move with the tune,
        # as in a hymn, taking turns leaves the tune bare, and beats with whole chords have more to say.
        SLOWER = T.let(
          [
            [Way.new(pace: :eighths)],
            [Way.new(pace: :eighths, **IN_TURNS), Way.new(pace: :beats)],
            [Way.new(pace: :beats, **IN_TURNS)]
          ].freeze,
          T::Array[T::Array[Way]]
        )

        # most is what the hands may have to do, and simplify makes a version for a ceiling, in some way. The version stays
        # below the grade hardest.
        T::Sig::WithoutRuntime.sig {
          params(
            full: Tabs::Tab,
            most: Float,
            hardest: Float,
            simplify: T.proc.params(ceiling: Float, way: Way).returns(Tabs::Tab)
          )
            .void
        }
        def initialize(full, most:, hardest: HARDEST, &simplify)
          @full = full
          @hardest = hardest
          @top = T.let(most - Allowance::HALF_LEVEL, Float)
          @simplify = simplify
          @tried = T.let([], T::Array[Tabs::Tab])
          @grades = T.let({}.compare_by_identity, T::Hash[Tabs::Tab, Float])
        end

        # The fullest within the grade that sounds most like the piece, or else the one that comes nearest to it. Nil if none
        # is the piece.
        T::Sig::WithoutRuntime.sig { returns(T.nilable(Tabs::Tab)) }
        def call
          thinned || in_turns || slower || eased(T.must(SLOWER.last&.last)) || easiest(@tried)
        end

        # above is how much harder than the grade it may be.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, above: Float).returns(T::Boolean) }
        def within?(tab, above: 0.0) = grade_of(tab) < @hardest + above - FINISH

        # Whether a version with the rhythm of the piece can be within the grade. If one note where the accompaniment moves on
        # is too much, everything that has more is. In 42 pieces it never was otherwise.
        T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
        def possible? = within?(made(@top, Way.new(least: Shedding::INNER)))

        private

        # With all of its chords, or with less in those of all measures: what is doubled goes first, and in the end all but
        # one note where the accompaniment moves on. If that isn't enough, nothing before it is.
        T::Sig::WithoutRuntime.sig { returns(T.nilable(Tabs::Tab)) }
        def thinned
          return unless possible?

          steps = (0..Shedding::INNER).lazy
          steps.map { |least| Way.new(least:) }.find { |way| fine?(made(@top, way), way:) }&.then { |way|
            made(@top, way)
          }
        end

        # The easiest with the rhythm that was written, though it may be a little too hard.
        T::Sig::WithoutRuntime.sig { returns(T.nilable(Tabs::Tab)) }
        def in_turns
          made(@top, Way.new(**IN_TURNS))
          easiest(@tried.select { |tab| within?(tab, above: RHYTHM) && whole?(tab) })
        end

        # The first that is within the grade and has its accompaniment on the eighth notes or the beats.
        T::Sig::WithoutRuntime.sig { returns(T.nilable(Tabs::Tab)) }
        def slower
          SLOWER
            .lazy
            .filter_map { |ways|
              fine = ways.map { |way| [way, made(@top, way)] }.select { |way, tab| fine?(tab, way:) }
              fine.map(&:last).max_by { |tab| tab.spans.size }
            }
            .first
        end

        # The most of a way that is within the grade, with less in the hardest measures but not in the tune.
        T::Sig::WithoutRuntime.sig { params(way: Way).returns(T.nilable(Tabs::Tab)) }
        def eased(way)
          tune = TUNE_EASED * made(@top, way).markings.lead.size
          ceilings = (1..((@top - LOWEST) / FINE).floor).map { |step| @top - FINE * step }
          # With a lower ceiling there is less of it, so nobody has to look below one that lost too much.
          found = ceilings.bsearch { |ceiling|
            made(ceiling, way, tune:).then { |tab| within?(tab) || !@tried.include?(tab) }
          }
          found && made(found, way, tune:).then { |tab| tab if fine?(tab, way:) && @tried.include?(tab) }
        end

        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, way: Way).returns(T::Boolean) }
        def fine?(tab, way:) = within?(tab) && !lost?(tab, way:) && whole?(tab)

        # One version, and a note of it if it is still the piece, with at least so many notes of the tune.
        T::Sig::WithoutRuntime.sig { params(ceiling: Float, way: Way, tune: Float).returns(Tabs::Tab) }
        def made(ceiling, way, tune: 0.0)
          tab = @simplify.call(ceiling, way)
          @tried << tab unless lost?(tab, way:) || tab.markings.lead.size < tune
          tab
        end

        # A rest for the hand comes before the grade.
        T::Sig::WithoutRuntime.sig { params(tabs: T::Array[Tabs::Tab]).returns(T.nilable(Tabs::Tab)) }
        def easiest(tabs)
          calm = tabs.select { |tab| whole?(tab) }
          (calm.empty? ? tabs : calm).min_by { |tab| grade_of(tab) }
        end

        # Whether it gives the left hand a rest.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T::Boolean) }
        def whole?(tab) = !Settling.needed?(tab)

        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(Float) }
        def grade_of(tab) = @grades[tab] ||= Grading::Abrsm.estimate(tab)

        # Whether it isn't the piece any more, or has holes in its accompaniment.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, way: Way).returns(T::Boolean) }
        def lost?(tab, way:)
          !same_piece?(tab) || off_beats(tab) < FIGURE_KEPT.fetch(way.pace) * off_beats(@full)
        end

        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T::Boolean) }
        def same_piece?(tab)
          tab.markings.lead.size >= TUNE_KEPT * @full.markings.lead.size && basses(tab) >= BASS_KEPT * basses(@full)
        end

        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(Integer) }
        def off_beats(tab) = tab.steps.count { |step| !tab.measure_at(step.tick).on_beat?(step.tick) }

        # The strong beats that have one.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(Integer) }
        def basses(tab)
          tab.steps.count { |step|
            tab.measure_at(step.tick).on_strong_beat?(step.tick) && T.must(step.ends.keys.min) < BASS_BELOW
          }
        end
      end
    end
  end
end
