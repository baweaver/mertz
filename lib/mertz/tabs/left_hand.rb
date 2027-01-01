# typed: strict
# frozen_string_literal: true

module Mertz
  module Tabs
    # Where the left hand is, as guitar music prints it: a Roman numeral where the hand moves, with a C where the
    # first finger lies across the strings, and the fingers of the first grip there.
    #
    # The hand stays in a position for as long as the fingers fit it, so there are as few numerals as can be.
    class LeftHand
      extend T::Sig

      # The number of each fret that a hand can be at.
      NUMERALS = T.let(
        %w[0 I II III IV V VI VII VIII IX X XI XII XIII XIV XV XVI XVII XVIII XIX XX XXI XXII XXIII XXIV].freeze,
        T::Array[String]
      )

      BARRE = "C "
      HALF_BARRE = "½C "

      # What to print at an onset. fingers are by string.
      class Mark < T::Struct
        const :label, String
        const :fingers, T::Hash[Integer, Integer], default: {}
      end

      # Onsets that the hand plays without a move, and where its first finger may be.
      class Stay < T::Struct
        const :steps, T::Array[Guitar::Step]
        prop :range, T::Range[Integer]
      end

      # Tick => what to print there.
      T::Sig::WithoutRuntime.sig { params(steps: T::Array[Guitar::Step]).returns(T::Hash[Integer, Mark]) }
      def self.marks(steps) = new(steps).marks

      T::Sig::WithoutRuntime.sig { params(steps: T::Array[Guitar::Step]).void }
      def initialize(steps)
        @steps = T.let(steps.reject { |step| step.shape.fingers.empty? }, T::Array[Guitar::Step])

        # Music that is played as written has the fingers of each chord by itself, with the first one on its lowest
        # fret. Those say nothing about where the hand is.
        @loose = T.let(
          @steps.none? { |step| step.shape.fingers.values.min != 1 },
          T::Boolean
        )
      end

      # The first position is where a guitarist starts, so it isn't printed there.
      T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, Mark]) }
      def marks
        position = 1
        stays.each_with_object({}) do |stay, found|
          before = position
          position = position_in(stay, before:)
          found.merge!(marks_in(stay, position:, moved: position != before))
        end
      end

      private

      T::Sig::WithoutRuntime.sig do
        params(stay: Stay, position: Integer, moved: T::Boolean).returns(T::Hash[Integer, Mark])
      end
      def marks_in(stay, position:, moved:)
        found = T.let({}, T::Hash[Integer, Mark])
        first = T.must(stay.steps.first)
        barred = stay.steps.find { |step| step.shape.barre.positive? }
        found[barred.tick] = Mark.new(label: label(position, shape: barred.shape)) if barred
        return found unless moved

        found[first.tick] = Mark.new(
          label: label(position, shape: first.shape),
          fingers: fingers(first.shape, position:)
        )
        found
      end

      # Where the fewest fingers have to reach, and of those the nearest to where the hand was. Without a barre that may
      # be one fret from where most of it was found.
      T::Sig::WithoutRuntime.sig { params(stay: Stay, before: Integer).returns(Integer) }
      def position_in(stay, before:)
        ranges = stay.steps.map { |step| positions(step.shape) }
        near = [stay.range.begin - 1, 1].max..stay.range.end + 1
        near = stay.range if stay.steps.any? { |step| step.shape.barre.positive? }
        T.must(near.min_by { |position| [ranges.count { |range| !range.cover?(position) }, (position - before).abs] })
      end

      # As many onsets in a row as one position covers. A finger that reaches out of it for a moment doesn't move the hand.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Stay]) }
      def stays
        @steps.each_with_index.with_object(T.let([], T::Array[Stay])) do |(step, index), found|
          range = positions(step.shape)
          stay = found.last
          both = stay && shared(stay, range)
          if stay && both
            stay.steps << step
            stay.range = both
          elsif stay && reached?(stay, step, following: @steps[index + 1])
            stay.steps << step
          else
            found << Stay.new(steps: [step], range:)
          end
        end
      end

      # Where the hand can play this and all of the stay, or nil if it can't.
      T::Sig::WithoutRuntime.sig { params(stay: Stay, range: T::Range[Integer]).returns(T.nilable(T::Range[Integer])) }
      def shared(stay, range)
        lowest = [stay.range.begin, range.begin].max
        highest = [stay.range.end, range.end].min
        lowest..highest if lowest <= highest
      end

      # Whether it is one fret out of the hand's position, and what follows is back in it.
      T::Sig::WithoutRuntime.sig do
        params(stay: Stay, step: Guitar::Step, following: T.nilable(Guitar::Step)).returns(T::Boolean)
      end
      def reached?(stay, step, following:)
        range = positions(step.shape)
        return false if following.nil? || step.shape.barre.positive?
        return false unless shared(stay, range.begin - 1..range.end + 1)

        !shared(stay, positions(following.shape)).nil?
      end

      # Where the first finger may be for a grip. A barre leaves no choice.
      T::Sig::WithoutRuntime.sig { params(shape: Guitar::Hand::Shape).returns(T::Range[Integer]) }
      def positions(shape)
        low = T.must(shape.lowest)
        return low..low if shape.barre.positive?
        return loose_positions(shape) if @loose

        firsts = fretted(shape).map { |string, fret| [fret - shape.fingers.fetch(string) + 1, 1].max }
        T.must(firsts.min)..T.must(firsts.max)
      end

      # Wherever its four frets cover the grip and there are fingers left for it.
      T::Sig::WithoutRuntime.sig { params(shape: Guitar::Hand::Shape).returns(T::Range[Integer]) }
      def loose_positions(shape)
        low, high = T.must(shape.lowest), T.must(shape.highest)
        spare = Guitar::Hand::FINGERS - T.must(shape.fingers.values.max)
        lowest = [1, low - spare, high - Guitar::Hand::POSITION + 1].max
        [lowest, low].min..low
      end

      # String => fret, for those that a finger is on.
      T::Sig::WithoutRuntime.sig { params(shape: Guitar::Hand::Shape).returns(T::Hash[Integer, Integer]) }
      def fretted(shape)
        shape.places.to_h { |place| [place[1], place[2]] }.select { |string, _| shape.fingers.key?(string) }
      end

      T::Sig::WithoutRuntime.sig { params(position: Integer, shape: Guitar::Hand::Shape).returns(String) }
      def label(position, shape:)
        numeral = NUMERALS.fetch(position)
        return numeral unless shape.barre.positive?

        (shape.barre >= Guitar::Hand::WHOLE_BARRE ? BARRE : HALF_BARRE) + numeral
      end

      # The first finger of a barre has its mark already.
      T::Sig::WithoutRuntime.sig {
        params(shape: Guitar::Hand::Shape, position: Integer).returns(T::Hash[Integer, Integer])
      }
      def fingers(shape, position:)
        return shape.fingers.reject { |_, finger| finger == 1 } if shape.barre.positive?
        return shape.fingers unless @loose

        higher = T.must(shape.lowest) - position
        fingers = shape.fingers.transform_values { |finger| finger + higher }
        # A grip that reaches out of the position says nothing about its fingers.
        fingers.values.all?(1..Guitar::Hand::FINGERS) ? fingers : {}
      end
    end
  end
end
