# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Piano
      # There is a moment where no hand can hold any of the voicings.
      class Stuck < Error
        extend T::Sig

        T::Sig::WithoutRuntime.sig { returns(Integer) }
        attr_reader :tick

        T::Sig::WithoutRuntime.sig { params(tick: Integer).void }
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

        # What a path would be: its total, where it comes from, the voicing, its shape and the hand.
        Way = T.type_alias { [Float, Path, Voicing, Guitar::Hand::Shape, T.nilable(Integer)] }

        T::Sig::WithoutRuntime.sig { params(tuning: T::Array[Integer], clock: Songs::Clock, hand: Guitar::Hand).void }
        def initialize(tuning:, clock:, hand: Guitar::Hand.fitted)
          @tuning = tuning
          @clock = clock
          @hand = hand
        end

        # A shape for each moment.
        T::Sig::WithoutRuntime.sig { params(moments: T::Array[Moment]).returns(T::Array[Guitar::Hand::Shape]) }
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

        T::Sig::WithoutRuntime.sig { params(paths: T::Array[Path], moment: Moment).returns(T::Array[Path]) }
        def advance(paths, moment:)
          now = @clock.seconds_at(moment.tick)
          best = T.let({}, T::Hash[T::Array[T.untyped], Way])
          moment.voicings.each do |voicing|
            fingerings(voicing).each { |shape| keep_cheapest(best, paths:, voicing:, shape:, now:) }
          end

          raise Stuck.new(moment.tick) if best.empty?

          Common::Sorting.stable_sort_by(best.values, &:first).first(BEAM).map { |way| path_of(way, now:) }
        end

        T::Sig::WithoutRuntime.sig { params(voicing: Voicing).returns(T::Array[Guitar::Hand::Shape]) }
        def fingerings(voicing) = @hand
          .shapes_for(voicing.pitches.sort, tuning: @tuning)
          .first(SHAPES)

        # Only the cheapest way into each position matters from here on, so nothing is built for the others.
        T::Sig::WithoutRuntime.sig do
          params(
            best: T::Hash[T::Array[T.untyped], Way],
            paths: T::Array[Path],
            voicing: Voicing,
            shape: Guitar::Hand::Shape,
            now: Float
          )
            .void
        end
        def keep_cheapest(best, paths:, voicing:, shape:, now:)
          ways = T.let({}, T::Hash[T.nilable(Integer), Way])
          paths.each do |path|
            fretted_at = path.fretted_at
            gap = fretted_at ? now - fretted_at : Guitar::Solver::LONG_AGO
            moved, hand = @hand.transition(from: path.shape, hand: path.hand, to: shape, gap:)
            total = path.total + voicing.cost + shape.cost + moved
            known = ways[hand]
            ways[hand] = [total, path, voicing, shape, hand] if known.nil? || total < known.first
          end

          ways.each do |hand, way|
            known = best[[shape.places, hand]]
            best[[shape.places, hand]] = way if known.nil? || way.first < known.first
          end
        end

        T::Sig::WithoutRuntime.sig { params(way: Way, now: Float).returns(Path) }
        def path_of(way, now:)
          total, previous, voicing, shape, hand = way
          Path.new(total:, voicing:, shape:, hand:, fretted_at: shape.hand ? now : previous.fretted_at, previous:)
        end
      end
    end
  end
end
