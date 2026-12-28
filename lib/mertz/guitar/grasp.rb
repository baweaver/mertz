# typed: strict
# frozen_string_literal: true

module Mertz
  module Guitar
    # A finger on a string, and until when it has to stay there.
    class Held < T::Struct
      const :finger, Integer
      const :string, Integer
      const :fret, Integer
      const :pitch, Integer
      const :stop, Integer

      # What it costs for each second that is lost of it.
      const :worth, Float
    end

    # What one hand can hold at a time: fingers in the order of the frets, no farther apart than they stretch.
    # Only the first finger can lie across several strings.
    module Grasp
      extend T::Sig

      # Two fingers on one fret lie more easily with the lower one nearer to the bass.
      CROSSED = 1.5

      # Per finger that isn't where it would lie with one finger to a fret.
      SPREAD = 0.6

      # The ring finger and the little finger are weaker.
      WEAK = T.let([0.0, 0.0, 0.0, 0.1, 0.25].freeze, T::Array[Float])

      BARRE = 1.0

      # Every way to put fingers on these places.
      sig { params(places: T::Array[Place]).returns(T::Array[T::Array[[Place, Integer]]]) }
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
      sig { params(fingers: T::Array[Held], open: T::Array[Integer]).returns(T::Boolean).checked(:never) }
      def self.holds?(fingers, open: [])
        return true if fingers.empty?
        return false if Haste.spread_of(fingers.map(&:fret)) > Hand::MAX_SPAN

        sorted = fingers.sort_by { |one| [one.finger, one.fret] }
        Common::Neighbors.in(sorted).all? { |one, other| beside?(one, other) } && !muted?(fingers, open:)
      end

      # What it costs to hold them, beyond a relaxed hand.
      sig { params(fingers: T::Array[Held]).returns(Float).checked(:never) }
      def self.cost(fingers)
        return 0.0 if fingers.empty?

        base = seat(fingers)
        total = fingers.sum(0.0) { |one| WEAK.fetch(one.finger) + SPREAD * (one.fret - one.finger + 1 - base).abs }
        total += BARRE if fingers.count { |one| one.finger == 1 } > 1
        total + CROSSED * fingers.combination(2).count { |one, other| crossed?(T.must(one), T.must(other)) }
      end

      # The fret that the first finger is over, as the middle of what the fingers say.
      sig { params(fingers: T::Array[Held]).returns(Integer).checked(:never) }
      def self.seat(fingers)
        frets = fingers.map { |one| one.fret - one.finger + 1 }.sort
        [T.must(frets[frets.size / 2]), 1].max
      end

      # The places with a finger on each of them.
      sig {
        params(places: T::Array[Place], fingers: T::Array[Integer]).returns(T::Array[T::Array[[Place, Integer]]])
      }
      def self.spread_out(places, fingers:)
        return [] if places.size > fingers.size

        fingers.permutation(places.size).map { |some|
          places.each_with_index.map { |place, at| [place, some.fetch(at)] }
        }
      end

      # Whether the first finger lies over a string that should sound open.
      sig { params(fingers: T::Array[Held], open: T::Array[Integer]).returns(T::Boolean).checked(:never) }
      def self.muted?(fingers, open:)
        across = fingers.select { |one| one.finger == 1 }.map(&:string)
        across.size > 1 && open.any? { |string| string > T.must(across.min) }
      end

      sig { params(one: Held, other: Held).returns(T::Boolean).checked(:never) }
      def self.beside?(one, other)
        apart = other.finger - one.finger
        return one.finger == 1 && one.fret == other.fret if apart.zero?

        other.fret >= one.fret &&
          Haste.spread_of([one.fret, other.fret]) <= Hand::STRETCH_PER_FINGER *
          apart +
          Hand::STRETCH_SLACK
      end

      sig { params(one: Held, other: Held).returns(T::Boolean).checked(:never) }
      def self.crossed?(one, other)
        one.fret == other.fret &&
          one.finger != other.finger &&
          (one.finger < other.finger) != (one.string < other.string)
      end

      private_class_method :spread_out, :muted?, :beside?, :crossed?
    end
  end
end
