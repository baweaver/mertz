# typed: strict
# frozen_string_literal: true

module Mertz
  module Guitar
    # A finger on a string, and until when it has to stay there.
    class Held
      extend T::Sig

      T::Sig::WithoutRuntime.sig { returns(Integer) }
      attr_reader :finger

      T::Sig::WithoutRuntime.sig { returns(Integer) }
      attr_reader :string

      T::Sig::WithoutRuntime.sig { returns(Integer) }
      attr_reader :fret

      T::Sig::WithoutRuntime.sig { returns(Integer) }
      attr_reader :pitch

      T::Sig::WithoutRuntime.sig { returns(Integer) }
      attr_reader :stop

      # What it costs for each second that is lost of it.
      T::Sig::WithoutRuntime.sig { returns(Float) }
      attr_reader :worth

      T::Sig::WithoutRuntime.sig {
        params(finger: Integer, string: Integer, fret: Integer, pitch: Integer, stop: Integer, worth: Float).void
      }
      def initialize(finger:, string:, fret:, pitch:, stop:, worth:)
        @finger = finger
        @string = string
        @fret = fret
        @pitch = pitch
        @stop = stop
        @worth = worth
      end
    end

    # What one hand can hold at a time: fingers in the order of the frets, no farther apart than they stretch.
    # Only the first finger can lie across several strings.
    module Grasp
      extend T::Sig

      # Two fingers on one fret lie more easily with the lower one nearer to the bass.
      CROSSED = 1.5

      # The same for the ring finger and the little finger, which hardly move without each other.
      TWISTED = 3.0

      # Per finger that isn't where it would lie with one finger to a fret.
      SPREAD = 0.6

      # The ring finger and the little finger are weaker.
      WEAK = T.let([0.0, 0.0, 0.0, 0.2, 0.5].freeze, T::Array[Float])

      BARRE = 1.0

      # Strings from the ring finger to the little finger, if that one is a fret lower.
      LEAN = 3

      # Strings from the little finger to the ring finger from which on they are in each other's way.
      APART = 2

      # Every way to put fingers on these places.
      T::Sig::WithoutRuntime.sig { params(places: T::Array[Place]).returns(T::Array[T::Array[[Place, Integer]]]) }
      def self.ways(places)
        return [[]] if places.empty?

        low = T.must(places.map(&:last).min)
        under, over = places.partition { |place| place.last == low }
        one_each = spread_out(places, fingers: (1..Hand::FINGERS).to_a)
        return one_each if under.one?

        barred = under.map { |place| T.let([place, 1], [Place, Integer]) }
        one_each + spread_out(over, fingers: (2..Hand::FINGERS).to_a).map { |rest| barred + rest }
      end

      # Whether one hand holds all of them. open has the strings that sound without a finger.
      T::Sig::WithoutRuntime.sig { params(fingers: T::Array[Held], open: T::Array[Integer]).returns(T::Boolean) }
      def self.holds?(fingers, open: [])
        return true if fingers.empty?
        return false if Haste.spread_of(fingers.map(&:fret)) > Hand::MAX_SPAN

        sorted = fingers.sort_by { |one| [one.finger, one.fret] }
        Common::Neighbors.in(sorted).all? { |one, other| beside?(one, other) } && !mutes?(fingers, strings: open)
      end

      # What it costs to hold them, beyond a relaxed hand.
      T::Sig::WithoutRuntime.sig { params(fingers: T::Array[Held]).returns(Float) }
      def self.cost(fingers)
        return 0.0 if fingers.empty?

        base = seat(fingers)
        total = fingers.sum(0.0) { |one| WEAK.fetch(one.finger) + SPREAD * (one.fret - one.finger + 1 - base).abs }
        total += BARRE if fingers.count { |one| one.finger == 1 } > 1
        total + fingers.combination(2).sum(0.0) { |one, other| crossing(T.must(one), T.must(other)) }
      end

      # The fret that the first finger is over, as the middle of what the fingers say. A hand that was at a fret before is
      # still there if that lies between what they say: two fingers side by side on one fret don't move it.
      T::Sig::WithoutRuntime.sig { params(fingers: T::Array[Held], before: T.nilable(Integer)).returns(Integer) }
      def self.seat(fingers, before: nil)
        frets = fingers.map { |one| one.fret - one.finger + 1 }.sort
        return before if before&.between?(frets.fetch(0), frets.fetch(-1))

        [frets.fetch(frets.size / 2), 1].max
      end

      # The places with a finger on each of them.
      T::Sig::WithoutRuntime.sig {
        params(places: T::Array[Place], fingers: T::Array[Integer]).returns(T::Array[T::Array[[Place, Integer]]])
      }
      def self.spread_out(places, fingers:)
        return [] if places.size > fingers.size

        fingers.permutation(places.size).map { |some|
          places.each_with_index.map { |place, at| [place, some.fetch(at)] }
        }
      end

      # Whether the first finger lies over one of these strings, which should sound open.
      T::Sig::WithoutRuntime.sig { params(fingers: T::Array[Held], strings: T::Array[Integer]).returns(T::Boolean) }
      def self.mutes?(fingers, strings:)
        across = fingers.select { |one| one.finger == 1 }.map(&:string)
        across.size > 1 && strings.any? { |string| string > T.must(across.min) }
      end

      T::Sig::WithoutRuntime.sig { params(one: Held, other: Held).returns(T::Boolean) }
      def self.beside?(one, other)
        apart = other.finger - one.finger
        return one.finger == 1 && one.fret == other.fret if apart.zero?

        (other.fret >= one.fret || leaning?(one, other)) &&
          Haste.spread_of([one.fret, other.fret]) <= Hand::STRETCH_PER_FINGER *
          apart +
          Hand::STRETCH_SLACK
      end

      # The little finger is short and the hand lies at an angle, so nearer to the treble it comes down one fret below the
      # ring finger.
      T::Sig::WithoutRuntime.sig { params(one: Held, other: Held).returns(T::Boolean) }
      def self.leaning?(one, other)
        one.finger == Hand::FINGERS - 1 && other.fret == one.fret - 1 && other.string - one.string >= LEAN
      end

      # What it costs that the higher of two fingers lies nearer to the bass, on one fret with the lower one. The little
      # finger doesn't go past the ring finger easily for the next fret either.
      T::Sig::WithoutRuntime.sig { params(one: Held, other: Held).returns(Float) }
      def self.crossing(one, other)
        return crossing(other, one) if one.finger > other.finger
        return 0.0 if one.finger == other.finger || one.string < other.string

        weak = one.finger == Hand::FINGERS - 1
        return weak ? TWISTED : CROSSED if one.fret == other.fret

        weak && other.fret == one.fret + 1 && one.string - other.string >= APART ? TWISTED : 0.0
      end

      private_class_method :spread_out, :beside?, :leaning?, :crossing
    end
  end
end
