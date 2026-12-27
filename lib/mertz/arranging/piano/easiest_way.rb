# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Piano
      # There is a moment where no hand can hold any of the voicings.
      class Stuck < Error
        extend T::Sig

        sig { returns(Integer) }
        attr_reader :tick

        sig { params(tick: Integer).void }
        def initialize(tick)
          @tick = tick
          super("nothing can be held at tick #{tick}")
        end
      end

      # Picks one voicing for each moment, so that the whole piece is as easy to play and
      # loses as little as it can. A voicing is good if it sounds well and lies near where
      # the hand already is.
      class EasiestWay
        extend T::Sig

        # How many ways to finger a voicing to try, and how many paths to keep.
        SHAPES = 5
        BEAM = 80

        # One way to play a moment, linked back to the ones before it.
        class Path < T::Struct
          const :total, Float, default: 0.0
          const :voicing, T.nilable(Voicing)
          const :shape, T.nilable(Guitar::Hand::Shape)
          const :hand, T.nilable(Integer)

          # When the hand last had to be somewhere.
          const :fretted_at, T.nilable(Float)
          const :previous, T.nilable(Path)
        end

        sig { params(tuning: T::Array[Integer], clock: Songs::Clock, hand: Guitar::Hand).void }
        def initialize(tuning:, clock:, hand: Guitar::Hand.fitted)
          @tuning = tuning
          @clock = clock
          @hand = hand
        end

        # A shape for each moment.
        sig { params(moments: T::Array[Moment]).returns(T::Array[Guitar::Hand::Shape]) }
        def shapes(moments)
          paths = T.let([Path.new], T::Array[Path])
          moments.each { |moment| paths = advance(paths, moment:) }
          path = T.let(paths.min_by(&:total), T.nilable(Path))
          chosen = T.let([], T::Array[Guitar::Hand::Shape])
          while path && (shape = path.shape)
            chosen.unshift(shape)
            path = path.previous
          end

          chosen
        end

        private

        sig { params(paths: T::Array[Path], moment: Moment).returns(T::Array[Path]) }
        def advance(paths, moment:)
          now = @clock.seconds_at(moment.tick)
          arrivals = moment.voicings.flat_map do |voicing|
            fingerings(voicing).flat_map { |shape|
              paths.map { |path| arrive(path, voicing:, shape:, now:) }
            }
          end

          raise Stuck.new(moment.tick) if arrivals.empty?

          # Only the cheapest way into each position matters from here on.
          same = arrivals.group_by { |path| [T.must(path.shape).places, path.hand] }.values
          best = same.map { |ways| T.must(ways.min_by(&:total)) }
          Common::Sorting.stable_sort_by(best, &:total).first(BEAM)
        end

        sig { params(voicing: Voicing).returns(T::Array[Guitar::Hand::Shape]) }
        def fingerings(voicing) = @hand
          .shapes_for(voicing.pitches.sort, tuning: @tuning)
          .first(SHAPES)

        sig do
          params(path: Path, voicing: Voicing, shape: Guitar::Hand::Shape, now: Float)
            .returns(Path)
            .checked(:never)
        end
        def arrive(path, voicing:, shape:, now:)
          fretted_at = path.fretted_at
          gap = fretted_at ? now - fretted_at : Guitar::Solver::LONG_AGO
          moved, hand = @hand.transition(from: path.shape, hand: path.hand, to: shape, gap:)
          Path.new(
            total: path.total + voicing.cost + shape.cost + moved,
            voicing:,
            shape:,
            hand:,
            fretted_at: shape.hand ? now : fretted_at,
            previous: path
          )
        end
      end
    end
  end
end
