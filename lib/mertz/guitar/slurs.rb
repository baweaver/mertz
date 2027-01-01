# typed: strict
# frozen_string_literal: true

module Mertz
  module Guitar
    # Notes that the left hand sounds without a pluck. A finger comes down on a string that still sounds (a hammer-on), or
    # leaves it for a finger that is there already or for the open string (a pull-off).
    #
    # A plucked note needs both hands at the same moment, and that is what a quick step up on one string has no time for. In
    # a slur the finger sounds the note as it lands, so nothing has to meet. It saves no way: both notes have to lie under
    # one hand, together with all that it holds, and a shift takes as long as ever.
    module Slurs
      extend T::Sig

      # Seconds from the note before. Anything slower is as well plucked, since both hands get to a chord in as much. The
      # shortest is a trill of twelve notes a second. Of 1,585 steps within QUICK in graded guitar pieces, three in four take
      # as long.
      QUICK = 0.15
      SHORTEST = 0.08

      # The most frets between two notes, which is what lies under four fingers.
      REACH = T.let(Hand::POSITION - 1, Integer)

      # The most notes to a pluck. The string gets weaker with each.
      MOST = 3

      # The price of a plucked note that comes too soon, and of slurs into a beat or the half of one. A slurred note is
      # weaker than a plucked one, so it belongs between them, where it earns something.
      LATE = 10
      ON_BEAT = 2
      ON_HALF = 1
      BETWEEN = -1

      # What sounds when a step is struck, by its string.
      Sounding = T.type_alias { T::Hash[Integer, [Place, Integer]] }

      # The notes of a tab to slur. fingers says whether its fingers are those of the whole piece, and not of each chord by
      # itself. Then they have to be able to do it.
      T::Sig::WithoutRuntime.sig {
        params(steps: T::Array[Step], clock: Songs::Clock, measures: T::Array[Songs::Measure], fingers: T::Boolean)
          .returns(T::Set[Strike])
      }
      def self.in(steps, clock:, measures:, fingers: false)
        late = Haste.in(steps, clock:).to_set
        runs(steps, clock:, fingers:)
          .flat_map { |run|
            prices = run.map { |step| [late.include?(step.tick) ? LATE : 0, price_at(step.tick, measures:)] }
            groups(prices).flat_map { |group| run[group].to_a.drop(1) }
          }
          .to_set { |step| [step.tick, T.must(step.shape.pitches.first)] }
      end

      # Those of somebody's slurs that a fingering can play: both notes on one string, and nothing else on it between them.
      # plain are notes that are no part of a slur, such as harmonics.
      T::Sig::WithoutRuntime.sig {
        params(steps: T::Array[Step], slurs: T::Set[Strike], plain: T::Set[Strike]).returns(T::Set[Strike])
      }
      def self.fitting(steps, slurs:, plain: Set.new)
        return slurs if slurs.empty?

        origins(steps, slurs: slurs - plain)
          .select { |_, (tick, place)| !plain.include?([tick, place.first]) }
          .keys
          .to_set
      end

      # Slurred note => when the note that it comes from was struck, and where that is.
      T::Sig::WithoutRuntime.sig {
        params(steps: T::Array[Step], slurs: T::Set[Strike]).returns(T::Hash[Strike, [Integer, Place]])
      }
      def self.origins(steps, slurs:)
        last = T.let({}, T::Hash[Integer, [Integer, Place]])
        steps.each_with_object({}) do |step, found|
          step.shape.places.each do |place|
            before = last[place[1]]
            strike = [step.tick, place.first]
            found[strike] = before if before && slurs.include?(strike) && before.last[2] != place[2]
            last[place[1]] = [step.tick, place]
          end
        end
      end

      # Whether a hand can slur into a shape. held are the places that it goes on holding.
      T::Sig::WithoutRuntime.sig {
        params(from: Hand::Shape, to: Hand::Shape, seconds: Float, held: T::Array[Place]).returns(T::Boolean)
      }
      def self.joins?(from:, to:, seconds:, held: [])
        return false unless seconds.round(Haste::DIGITS).between?(SHORTEST, QUICK) && to.places.one?

        place = T.must(to.places.first)
        before = from.places.find { |other| other[1] == place[1] } or return false
        return false unless (before[2] - place[2]).abs.between?(1, REACH)

        others = held.select { |other| other[2].positive? && other[1] != place[1] }
        !Hand.yardstick.finger([*others, before, place].uniq.sort).nil?
      end

      # Whether a note that should be slurred isn't on a string that was just struck at another fret.
      T::Sig::WithoutRuntime.sig {
        params(from: T.nilable(Hand::Shape), to: Hand::Shape, tick: Integer, slurs: T::Set[Strike])
          .returns(T::Boolean)
      }
      def self.broken?(from, to, tick:, slurs:)
        return false if slurs.empty?

        slurred = to.places.select { |place| slurs.include?([tick, place.first]) }
        before = from&.places || []
        slurred.any? { |place| before.none? { |other| other[1] == place[1] && other[2] != place[2] } }
      end

      # Whether these two fingers can: a higher one comes down, or leaves a lower one behind. An open string has none.
      T::Sig::WithoutRuntime.sig { params(from: Hand::Shape, to: Hand::Shape).returns(T::Boolean) }
      def self.fingered?(from, to)
        _, string, fret = T.must(to.places.first)
        before = from.places.find { |other| other[1] == string } or return false
        one, other = from.fingers[string], to.fingers[string]
        one.nil? || other.nil? || (one <=> other) == (before[2] <=> fret)
      end

      # Steps in a row that could all be slurred, with the one that each row starts from. The fingers of a whole piece leave
      # what they can't hold with the note that comes, so there it is enough to look at those two.
      T::Sig::WithoutRuntime.sig {
        params(steps: T::Array[Step], clock: Songs::Clock, fingers: T::Boolean).returns(T::Array[T::Array[Step]])
      }
      def self.runs(steps, clock:, fingers:)
        sounding = T.let({}, Sounding)
        rows = steps.slice_when { |one, other|
          sounding = after(sounding, step: one)
          seconds = (clock.seconds_at(other.tick) - clock.seconds_at(one.tick)).round(Haste::DIGITS).to_f
          held = fingers ? [] : sounding.values.select { |_, stop| stop > other.tick }.map(&:first)
          joined = joins?(from: one.shape, to: other.shape, seconds:, held:)
          !joined || (fingers && !fingered?(one.shape, other.shape))
        }
        rows.select { |row| row.size > 1 }
      end

      T::Sig::WithoutRuntime.sig { params(sounding: Sounding, step: Step).returns(Sounding) }
      def self.after(sounding, step:)
        sounding.merge(step.shape.places.to_h { |place| [place[1], [place, step.ends.fetch(place.first, step.tick)]] })
      end

      T::Sig::WithoutRuntime.sig { params(tick: Integer, measures: T::Array[Songs::Measure]).returns(Integer) }
      def self.price_at(tick, measures:)
        measure = T.must(measures.bsearch { |one| one.stop > tick } || measures.last)
        into = tick - measure.start
        return ON_BEAT if (into % measure.beat).zero?

        (into % EIGHTH).zero? ? ON_HALF : BETWEEN
      end

      # Which notes of a row go to one pluck: the cheapest way to part it, with small groups before large ones. A price is
      # what a note costs plucked, and what it costs slurred.
      T::Sig::WithoutRuntime.sig { params(prices: T::Array[[Integer, Integer]]).returns(T::Array[T::Range[Integer]]) }
      def self.groups(prices)
        best = T.let([[0, []]], T::Array[[Integer, T::Array[T::Range[Integer]]]])
        prices.each_index do |last|
          ways = (1..[MOST, last + 1].min).map { |size|
            first = last - size + 1
            cost, before = T.must(best[first])
            slurred = T.must(prices[first + 1..last]).sum(&:last)
            [cost + T.must(prices[first]).first + slurred, [*before, first..last]]
          }
          best << ways.min_by.with_index { |(cost, _), index| [cost, index] }
        end

        T.must(best.last).last
      end

      private_class_method :runs, :after, :price_at, :groups
    end
  end
end
