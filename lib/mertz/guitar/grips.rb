# typed: strict
# frozen_string_literal: true

module Mertz
  module Guitar
    # How many new grips the left hand has to take in a row.
    #
    # Haste asks of each move by itself whether there is time for it. A hand that gets to every chord in time can still
    # have too many of them. A new grip is a chord that comes less than QUICK seconds after the last stroke, with a note
    # that no finger is on, where the hand has to move or to let go of something that it can't hold with it. A chord that
    # lies in the grip that is held isn't one, however often it is struck.
    class Grips
      extend T::Sig

      # Seconds => the most new grips in as many. Of the pieces from Grade 6 to 8 among the 299 that Haste comes from, 95 in
      # 100 have no more in their busiest passage of each length, and half of them have no more than 2, 2 and 3. That is as
      # Mertz fingers them. In 95 tabs that people typed the hand takes half again as many as when Mertz fingers the same
      # notes, so this is rather strict than loose.
      MOST = T.let({4.0 => 4, 8.0 => 6, 16.0 => 8}.freeze, T::Hash[Float, Integer])

      # With more time than this before a chord, it can be prepared.
      QUICK = 0.5

      # Seconds that a finger is counted as staying down after its note.
      HOLD = 1.5

      # Place => the second when it was last fretted.
      Held = T.type_alias { T::Hash[Place, Float] }

      # A part of a tab, from one tick to the last that is in it, with what the hand does there.
      class Passage < T::Struct
        extend T::Sig

        const :start, Integer
        const :stop, Integer
        const :seconds, Float
        const :grips, Integer

        # How often the hand changes its position.
        const :moves, Integer

        # How much of what a hand can do that is. More than 1 is too much.
        T::Sig::WithoutRuntime.sig { returns(Float) }
        def load = grips.fdiv(MOST.fetch(seconds))

        T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
        def over? = load > 1
      end

      # What is still held when a shape is struck.
      T::Sig::WithoutRuntime.sig { params(held: Held, shape: Hand::Shape, now: Float).returns(Held) }
      def self.staying(held, shape:, now:)
        held.select { |place, at|
          now - at <= HOLD && (!shape.strings.include?(place[1]) || shape.places.include?(place))
        }
      end

      # Whether the hand has to give up its grip for a shape. moved says whether it goes to another position. That alone
      # is no new grip: a finger on the third fret may be the ring finger of a hand that is on the first.
      T::Sig::WithoutRuntime.sig {
        params(held: Held, shape: Hand::Shape, now: Float, moved: T::Boolean).returns(T::Boolean)
      }
      def self.new?(held, shape:, now:, moved:)
        fretted = fretted(shape)
        staying = staying(held, shape:, now:).keys
        return false if (fretted - staying).empty?

        (moved && far?(held, fretted, now:)) || !together?(staying, fretted)
      end

      # Whether what was played last and what comes are further apart than a hand is wide.
      T::Sig::WithoutRuntime.sig { params(held: Held, fretted: T::Array[Place], now: Float).returns(T::Boolean) }
      def self.far?(held, fretted, now:)
        recent = held.filter_map { |place, at| place[2] if now - at <= HOLD }
        low, high = [*recent, *fretted.map { |place| place[2] }].minmax
        recent.empty? || Hand::FRET_MM.fetch(T.must(high)) - Hand::FRET_MM.fetch(T.must(low)) > Hand::MAX_SPAN
      end

      # What is held once a shape is down. A new grip keeps the fingers that played last, as far as they fit.
      T::Sig::WithoutRuntime.sig { params(held: Held, shape: Hand::Shape, now: Float, anew: T::Boolean).returns(Held) }
      def self.after(held, shape:, now:, anew:)
        down = fretted(shape)
        held = staying(held, shape:, now:)
        kept = held.keys
        if anew
          latest = kept.sort_by { |place| -held.fetch(place) }
          kept = latest.each_with_object([]) { |place, fitting|
            fitting << place if together?([*fitting, place], down)
          }
        end

        held.select { |place, _| kept.include?(place) }.merge(down.to_h { |place| [place, now] })
      end

      T::Sig::WithoutRuntime.sig { params(one: T::Array[Place], other: T::Array[Place]).returns(T::Boolean) }
      def self.together?(one, other) = !Hand.yardstick.finger((one | other).sort).nil?

      T::Sig::WithoutRuntime.sig { params(shape: Hand::Shape).returns(T::Array[Place]) }
      def self.fretted(shape) = shape.places.select { |place| place[2].positive? }

      private_class_method :staying, :far?, :fretted, :together?

      T::Sig::WithoutRuntime.sig { params(steps: T::Array[Step], clock: Songs::Clock).void }
      def initialize(steps, clock:)
        @steps = steps
        @clock = clock
        # Ticks of the new grips, and of the changes of position.
        @grips = T.let([], T::Array[Integer])
        @moves = T.let([], T::Array[Integer])
        follow
      end

      # Ticks of all new grips.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
      attr_reader :grips

      # Ticks where the hand goes to another position.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
      attr_reader :moves

      # The passage where the hand has the most to do for its length, or nil if it never takes a new grip in a hurry.
      T::Sig::WithoutRuntime.sig { returns(T.nilable(Passage)) }
      def busiest = passages.max_by(&:load)

      # Every passage with too many.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Passage]) }
      def over = passages.select(&:over?)

      private

      # One for each new grip and each length, beginning with it.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Passage]) }
      def passages
        @passages ||= T.let(
          MOST.keys.product(@grips).map { |seconds, start| passage(start, seconds:) },
          T.nilable(T::Array[Passage])
        )
      end

      T::Sig::WithoutRuntime.sig { params(start: Integer, seconds: Float).returns(Passage) }
      def passage(start, seconds:)
        finish = @clock.seconds_at(start) + seconds
        after = @steps.bsearch_index { |step| @clock.seconds_at(step.tick) >= finish } || @steps.size
        stop = T.must(@steps[after - 1]).tick
        grips, moves = [@grips, @moves].map { |ticks| ticks.count { |tick| tick.between?(start, stop) } }
        Passage.new(start:, stop:, seconds:, grips: T.must(grips), moves: T.must(moves))
      end

      # Goes through the piece with the hand.
      T::Sig::WithoutRuntime.sig { void }
      def follow
        held = T.let({}, Held)
        hand = T.let(nil, T.nilable(Integer))
        before = -QUICK
        @steps.each do |step|
          now, shape = @clock.seconds_at(step.tick), step.shape
          landed, = Hand.yardstick.move(hand, shape:)
          moved = !hand.nil? && landed != hand
          anew = Grips.new?(held, shape:, now:, moved:)
          @moves << step.tick if moved
          @grips << step.tick if anew && shape.frets.size > 1 && now - before < QUICK
          held = Grips.after(held, shape:, now:, anew:)
          hand, before = landed, now
        end
      end
    end
  end
end
