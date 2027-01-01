# typed: strict
# frozen_string_literal: true

module Mertz
  module Guitar
    # Whether the left hand gets from one place to the next in the time that there is.
    #
    # The times come from 299 pieces that examination boards have graded, with 28,000 such moves in them. Of the moves
    # as far as that, with as many fingers, 95 in 100 have at least so much time. What has less in those is mostly an
    # ornament. A finger that can be put down ahead of time doesn't have to move, so all that one hand can hold at once
    # counts as no move.
    module Haste
      extend T::Sig

      # The most frets that the hand shifts => seconds for one finger, for two, and for more.
      LEAST = T.let(
        {
          0 => [0.125, 0.20, 0.22],
          2 => [0.125, 0.25, 0.28],
          4 => [0.15, 0.32, 0.37],
          7 => [0.26, 0.42, 0.50],
          3 * OCTAVE => [0.28, 0.58, 0.67]
        }.freeze,
        T::Hash[Integer, T::Array[Float]]
      )

      # The same for every number of frets.
      LEAST_FOR = T.let(
        (0..T.must(LEAST.keys.last)).map { |frets| T.must(LEAST.find { |most, _| frets <= most }).last }.freeze,
        T::Array[T::Array[Float]]
      )

      # Seconds from one chord to the next, for both hands. In those pieces 95 in 100 have as much.
      CHORDS = 0.15

      # Frets between one chord and the next, from the nearest finger to the nearest, that are too many for a sixteenth and for an
      # eighth note. With more than UNHURRIED_JUMP seconds there is time for any of them.
      SIXTEENTH = T.let(BEAT / 4, Integer)
      JUMP_IN_SIXTEENTH = 3
      JUMP_IN_EIGHTH = 4

      # The digits of a second that count. A quarter of a beat at a tempo of 100 is just enough time, and adding up the
      # seconds before it may not make it a trillionth less.
      DIGITS = 3

      # What a move from one shape to another asks for: the places where a finger lands, and how many of them have to wait
      # for the last moment.
      class Move
        extend T::Sig

        T::Sig::WithoutRuntime.sig { returns(T::Array[Place]) }
        attr_reader :landing

        T::Sig::WithoutRuntime.sig { returns(T.nilable(Integer)) }
        attr_accessor :fingers

        T::Sig::WithoutRuntime.sig { params(landing: T::Array[Place], fingers: T.nilable(Integer)).void }
        def initialize(landing:, fingers: nil)
          @landing = landing
          @fingers = fingers
        end
      end

      # frets is how far the hand shifts.
      T::Sig::WithoutRuntime.sig {
        params(from: Hand::Shape, to: Hand::Shape, frets: Integer, seconds: Float)
          .returns(T::Boolean)
      }
      def self.too_fast?(from:, to:, frets:, seconds:)
        landing = moves(from, to).landing
        return false if landing.empty? || seconds >= least(landing.size, frets:)

        fingers = moves(from, to).fingers ||= moving(from, to, landing:)
        fingers.positive? && seconds < least(fingers, frets: fingers == landing.size ? frets : 0)
      end

      # The frets that lie between two chords, or less than nothing if they overlap.
      T::Sig::WithoutRuntime.sig { params(from: T::Array[Integer], to: T::Array[Integer]).returns(Integer) }
      def self.gap(from:, to:)
        [T.must(to.min) - T.must(from.max), T.must(from.min) - T.must(to.max)].max
      end

      # Whether no hand jumps over so many frets in that time.
      T::Sig::WithoutRuntime.sig { params(frets: Integer, ticks: Integer, seconds: Float).returns(T::Boolean) }
      def self.too_far?(frets, ticks:, seconds:)
        return false if ticks > EIGHTH || seconds.round(DIGITS) > Hand::UNHURRIED_JUMP

        frets > (ticks <= SIXTEENTH ? JUMP_IN_SIXTEENTH : JUMP_IN_EIGHTH)
      end

      # Ticks of the moments that the hands can't get to in time. A slurred note comes when its finger does, so it is never
      # late.
      T::Sig::WithoutRuntime.sig {
        params(steps: T::Array[Step], clock: Songs::Clock, slurs: T::Set[Strike]).returns(T::Array[Integer])
      }
      def self.in(steps, clock:, slurs: Set.new)
        ((moves_in(steps, clock:) - slurs.map(&:first)) | chords_in(steps, clock:)).sort
      end

      # The same for a tab, with its slurs.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T::Array[Integer]) }
      def self.of(tab) = self.in(tab.steps, clock: tab.clock, slurs: tab.markings.slurs)

      T::Sig::WithoutRuntime.sig { params(steps: T::Array[Step], clock: Songs::Clock).returns(T::Array[Integer]) }
      def self.chords_in(steps, clock:)
        Common::Neighbors.in(steps).filter_map do |before, step|
          next if [before, step].any? { |one| one.shape.places.one? }

          step.tick if seconds(before, step, clock:) < CHORDS
        end
      end

      T::Sig::WithoutRuntime.sig { params(steps: T::Array[Step], clock: Songs::Clock).returns(T::Array[Integer]) }
      def self.moves_in(steps, clock:)
        hand = T.let(nil, T.nilable(Integer))
        fretted = steps.select { |step| step.shape.hand }
        Common::Neighbors.in(fretted).filter_map do |before, step|
          hand ||= before.shape.hand
          landed, = Hand.yardstick.move(hand, shape: step.shape)
          frets, hand = (landed.to_i - hand.to_i).abs, landed
          gap = seconds(before, step, clock:)
          step.tick if too_fast?(from: before.shape, to: step.shape, frets:, seconds: gap)
        end
      end

      T::Sig::WithoutRuntime.sig { params(before: Step, step: Step, clock: Songs::Clock).returns(Float) }
      def self.seconds(before, step, clock:)
        (clock.seconds_at(step.tick) - clock.seconds_at(before.tick)).round(DIGITS).to_f
      end

      # The solver asks about the same two shapes thousands of times, and that was half of its work.
      T::Sig::WithoutRuntime.sig { params(from: Hand::Shape, to: Hand::Shape).returns(Move) }
      def self.moves(from, to)
        @moves ||= T.let({}.compare_by_identity, T.nilable(T::Hash[Hand::Shape, T::Hash[Hand::Shape, Move]]))
        known = @moves[from] ||= {}.compare_by_identity
        known[to] ||= Move.new(landing: landing(from, to))
      end

      # What wasn't held before.
      T::Sig::WithoutRuntime.sig { params(from: Hand::Shape, to: Hand::Shape).returns(T::Array[Place]) }
      def self.landing(from, to)
        to.places.select { |place| place[2].positive? && !from.places.include?(place) }
      end

      # How many of those have to wait for the last moment. If a hand can hold both at once, only what goes up on a
      # string that is in use does.
      T::Sig::WithoutRuntime.sig {
        params(from: Hand::Shape, to: Hand::Shape, landing: T::Array[Place]).returns(Integer)
      }
      def self.moving(from, to, landing:)
        strings = landing.map { |place| place[1] }
        kept = from.places.reject { |place| strings.include?(place[1]) || place[2].zero? }
        together = [*kept, *to.places.select { |place| place[2].positive? }].uniq.sort
        return landing.size if spread(from, to) > Hand::MAX_SPAN || Hand.yardstick.finger(together, usual: true).nil?

        landing.count { |place|
          from.places.any? { |other| other[1] == place[1] && other[2].between?(1, place[2]) }
        }
      end

      # In millimeters: from the lowest fret of the two to the highest.
      T::Sig::WithoutRuntime.sig { params(from: Hand::Shape, to: Hand::Shape).returns(Float) }
      def self.spread(from, to)
        spread_of([*from.frets, *to.frets])
      end

      T::Sig::WithoutRuntime.sig { params(frets: T::Array[Integer]).returns(Float) }
      def self.spread_of(frets)
        low, high = frets.minmax
        low && high ? Hand::FRET_MM.fetch(high) - Hand::FRET_MM.fetch(low) : 0.0
      end

      T::Sig::WithoutRuntime.sig { params(fingers: Integer, frets: Integer).returns(Float) }
      def self.least(fingers, frets:)
        times = LEAST_FOR.fetch(frets)
        times.fetch([fingers, times.size].min - 1)
      end

      private_class_method :chords_in, :moves_in, :seconds, :moves, :landing, :moving, :spread, :least
    end
  end
end
