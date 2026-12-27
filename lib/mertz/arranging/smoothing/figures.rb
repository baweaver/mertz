# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    class Smoothing
      # Makes an accompaniment out of a few measures, as Ideas does a tune.
      #
      # Sources
      # - M. Mauch, K. Noland and S. Dixon, "Using Musical Structure to Enhance Automatic Chord
      #   Transcription", 2009. https://ismir2009.ismir.net/proceedings/PS2-7.pdf
      # - K. Shibata, E. Nakamura and K. Yoshii, "Non-local musical statistics as guides for audio-to-score
      #   piano transcription", 2021. https://arxiv.org/abs/2008.12710
      #
      # Method
      # Every measure pays for how badly the accompaniment of another one fits what was heard in it: for a note
      # that nobody heard there, less if it only rings, and for each one of its own that is left out. It may go
      # up or down with the chord. Having one more measure costs something as well, and those that cost the least
      # together are what the piece is accompanied with. Then all the measures that go by the same one vote for
      # its notes, and it keeps as many as they usually have. Where a measure has another chord, its notes move to
      # the nearest ones that were heard there.
      #
      # Why it was chosen
      # Mauch and others wrote down the chords of a verse once and used them for every verse, which got them
      # right more often and made them easier to read. Written accompaniments come back note for note, and by the
      # measurements of Shibata and others that tells them from heard ones better than anything about a single
      # measure does.
      class Figures
        extend T::Sig

        # What one more measure costs with full freedom.
        NEW = 60.0

        # What a note costs that was only ringing, one that wasn't there, and one that is left out.
        RINGING = 0.3
        MADE_UP = 1.0
        LEFT_OUT = 0.5

        # What a beat costs on which nothing starts, not even the tune, and a rhythm that doubles or halves its
        # speed from each note to the next.
        EMPTY = 1.5
        UNEVEN = 1.0

        # What it costs that a measure has nothing in common with the rhythm of the one before.
        CHANGE = 1.5

        # Before there is any, more than one would cost, for each note.
        WITHOUT = 1.5

        # What it costs to go to another height, so that the same chord is the same notes.
        MOVED = 0.5

        # Ticks from the barline, the length and the pitch.
        Note = T.type_alias { [Integer, Integer, Integer] }
        Measured = T.type_alias { T::Array[Note] }

        # An option for a measure: how far up it goes there, and what it costs.
        class Fit < T::Struct
          const :option, T::Array[[Integer, Integer, Integer]]
          const :up, Integer
          const :cost, Float
        end

        # What there is in a measure: what was chosen for it, what starts, and what rings.
        class Heard < T::Struct
          const :measure, Measure
          const :sung, T::Array[Integer]
          const :chosen, T::Array[[Integer, Integer, Integer]]
          const :struck, T::Set[[Integer, Integer]]
          const :ringing, Spans
        end

        # tune is what it goes under, chosen the accompaniment so far, and heard everything that was heard.
        sig { params(chosen: Spans, tune: Spans, heard: Spans, measures: T::Array[Measure], freedom: Float).void }
        def initialize(chosen, tune:, heard:, measures:, freedom:)
          @measures = measures
          @freedom = freedom
          @heard = T.let(
            measures.map { |measure|
              heard_in(
                measure,
                chosen: inside(chosen, measure),
                sung: inside(tune, measure),
                heard: inside(heard, measure)
              )
            },
            T::Array[Heard]
          )
        end

        sig { returns(Spans) }
        def call
          full = @measures.each_index.reject { |index| @heard.fetch(index).chosen.empty? }
          found = full
            .group_by { |index| @measures.fetch(index).length }
            .values
            .map { |same| settled(same) }
            .reduce({}, :merge)
          @measures.each_with_index.flat_map { |measure, index|
            found.fetch(index, []).map { |start, length, pitch|
              [start + measure.start, start + length + measure.start, pitch]
            }
          }
        end

        private

        sig { params(line: Spans, measure: Measure).returns(Spans) }
        def inside(line, measure)
          line.select { |start, stop, _| start < measure.stop && stop > measure.start }.map { |start, stop, pitch|
            [start - measure.start, stop - measure.start, pitch]
          }
        end

        sig { params(measure: Measure, chosen: Spans, sung: Spans, heard: Spans).returns(Heard) }
        def heard_in(measure, chosen:, sung:, heard:)
          own = chosen.reject { |start, _, _| start.negative? }.map { |start, stop, pitch|
            [start, [stop, measure.length].min - start, pitch]
          }
          Heard.new(
            measure:,
            sung: sung.map(&:first).reject(&:negative?),
            chosen: own,
            struck: heard.to_set { |start, _, pitch| [start, pitch % OCTAVE] },
            ringing: heard
          )
        end

        # For measures as long as each other: what each of them gets.
        sig { params(same: T::Array[Integer]).returns(T::Hash[Integer, Measured]) }
        def settled(same)
          heard = same.map { |index| @heard.fetch(index) }
          fits = heard.map(&:chosen).uniq.to_h { |option| [option, heard.map { |one| fit(option, one) }] }
          few = ShortestList.of(
            fits.transform_values { |list| list.map(&:cost) },
            without: heard.map { |one| WITHOUT * one.chosen.size },
            cost: NEW * @freedom
          )
          shared(
            same.zip(in_a_row(few.map { |option| fits.fetch(option) })).to_h { |index, one| [index, T.must(one)] }
          )
        end

        sig { params(chosen: T::Hash[Integer, Fit]).returns(T::Hash[Integer, Measured]) }
        def shared(chosen)
          chosen.group_by { |_, one| one.option }.values.reduce({}) { |all, alike| all.merge(together(alike.to_h)) }
        end

        # One option for each measure, so that all of them cost the least and go on from each other.
        sig { params(options: T::Array[T::Array[Fit]]).returns(T::Array[Fit]) }
        def in_a_row(options)
          ways = options.map { |list| T.must(list.first).then { |one| [one.cost, [one]] } }
          (1...T.must(options.first).size).each do |at|
            ways = options.map { |list|
              one = T.must(list[at])
              total, line = T.must(ways.map { |sum, before| [sum + change(before.last, one), before] }.min_by(&:first))
              [total + one.cost, [*line, one]]
            }
          end

          T.must(ways.min_by(&:first)).last
        end

        sig { params(before: Fit, one: Fit).returns(Float) }
        def change(before, one)
          mine, theirs = [before, one].map { |fit| fit.option.map(&:first).uniq }
          mine, theirs = T.must(mine), T.must(theirs)
          CHANGE * (1 - (mine & theirs).size.fdiv((mine | theirs).size))
        end

        # What measures that go by the same option play, each at its height.
        sig { params(alike: T::Hash[Integer, Fit]).returns(T::Hash[Integer, Measured]) }
        def together(alike)
          bars = alike.map { |index, one| moved(@heard.fetch(index).chosen, -one.up) }
          figure = figure_of(bars)
          alike.to_h { |index, one| [index, as_heard(moved(figure, one.up), @heard.fetch(index))] }
        end

        # A note that nobody heard in a measure goes to the nearest one that sounds there, so that the figure stays
        # and the chord is right.
        sig { params(notes: Measured, heard: Heard).returns(Measured) }
        def as_heard(notes, heard)
          fixed = notes.map do |start, length, pitch|
            next [start, length, pitch] if missing(start, pitch, heard:) < MADE_UP

            sounds = heard.ringing.select { |from, to, _| from <= start && to > start }.map(&:last)
            near = sounds.map { |other| pitch + (other - pitch + OCTAVE / 2) % OCTAVE - OCTAVE / 2 }
            [start, length, near.min_by { |other| [(other - pitch).abs, other] } || pitch]
          end

          fixed.uniq { |start, _, pitch| [start, pitch] }
        end

        # The notes that most of them have, and as many as are usual. A note on the first beat comes before others.
        sig { params(bars: T::Array[Measured]).returns(Measured) }
        def figure_of(bars)
          votes = bars.flatten(1).group_by { |start, _, pitch| [start, pitch] }
          kept = votes.max_by(middle(bars.map(&:size))) { |(start, pitch), notes|
            [notes.size, start.zero? ? 1 : 0, -pitch, -start]
          }
          kept.map { |(start, pitch), notes| [start, middle(notes.map { |note| note[1] }), pitch] }.sort
        end

        sig { params(list: T::Array[Integer]).returns(Integer) }
        def middle(list) = T.must(list.sort[list.size / 2])

        sig { params(notes: Measured, up: Integer).returns(Measured) }
        def moved(notes, up) = notes.map { |start, length, pitch| [start, length, pitch + up] }

        # An option at the height where it goes with a measure best.
        sig { params(option: Measured, heard: Heard).returns(Fit) }
        def fit(option, heard)
          low, wanted = [option, heard.chosen].map { |notes| notes.map(&:last).min.to_i }
          near = wanted.to_i - low.to_i
          heights = [0, near, near.positive? ? near - OCTAVE : near + OCTAVE].uniq
          T.must(heights.map { |up| Fit.new(option:, up:, cost: cost(option, up, heard:)) }.min_by(&:cost))
        end

        sig { params(option: Measured, up: Integer, heard: Heard).returns(Float) }
        def cost(option, up, heard:)
          notes = moved(option, up)
          price(notes, heard:) + halting(notes, heard:) + (up.zero? ? 0.0 : MOVED)
        end

        sig { params(notes: Measured, heard: Heard).returns(Float) }
        def price(notes, heard:)
          own = heard.chosen.to_set { |start, _, pitch| [start, pitch] }
          mine = notes.to_set { |start, _, pitch| [start, pitch] }
          (mine - own).sum(0.0) { |start, pitch| missing(start, pitch, heard:) } + LEFT_OUT * (own - mine).size
        end

        # What it costs that nothing goes on, or in lurches, together with the tune.
        sig { params(notes: Measured, heard: Heard).returns(Float) }
        def halting(notes, heard:)
          places = [*notes.map(&:first), *heard.sung].uniq.sort
          gaps = [*places, heard.measure.length].each_cons(2).map { |one, other| [T.must(other) - T.must(one), 1].max }
          uneven = gaps.each_cons(2).sum(0.0) { |one, other| Math.log2(T.must(other).fdiv(T.must(one))).abs }
          EMPTY * (heard.measure.beat_places - places).size + UNEVEN * uneven / [gaps.size - 1, 1].max
        end

        sig { params(start: Integer, pitch: Integer, heard: Heard).returns(Float) }
        def missing(start, pitch, heard:)
          return 0.0 if heard.struck.include?([start, pitch % OCTAVE])

          rings = heard.ringing.any? { |from, to, other|
            from <= start && to > start && ((other - pitch) % OCTAVE).zero?
          }
          rings ? RINGING : MADE_UP
        end
      end
    end
  end
end
