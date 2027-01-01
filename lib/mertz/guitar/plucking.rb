# typed: strict
# frozen_string_literal: true

module Mertz
  module Guitar
    # Chooses which finger of the plucking hand plays each string: p the thumb, i the index, m
    # the middle and a the ring finger. It looks for the cheapest way through a whole tab.
    class Plucking
      extend T::Sig

      FINGERS = T.let(%w[p i m a].freeze, T::Array[String])
      THUMB = 0
      RING = 3

      # String => finger.
      Grasp = T.type_alias { T::Hash[Integer, Integer] }

      WEIGHTS = T.let(
        {
          # The thumb on the third string or higher, for each string.
          thumb_high: 1.2,
          # A finger on the fourth string or lower, for each string.
          finger_low: 0.5,
          # For each string that a finger is away from its own: the third for i, the second for
          # m and the first for a.
          away: 0.15,
          # The same finger twice in a row, with time to spare.
          again: 0.6,
          # The thumb twice in a row.
          thumb_again: 0.15,
          # A finger that is needed again too soon, for each time it is too quick.
          rushed: 1.0,
          # A finger that has to reach over the one that has just played.
          crossed: 0.8,
          # The ring finger, which is the weakest.
          ring: 0.1,
          # What the same fingers cost when a chord comes again, as a share. They can't take
          # turns there, and one motion of the hand plays them all.
          block: 0.3,
          # The thumb over several strings at once.
          sweep: 1.5
        }.freeze,
        T::Hash[Symbol, Float]
      )

      # The string where each finger is at home.
      HOME = T.let([1, 3, 4, 5].freeze, T::Array[Integer])

      # The highest string that the thumb plays as a matter of course.
      THUMB_STRING = 2

      # Seconds until a finger is ready again.
      READY = 0.3
      SHORTEST = 0.03

      # Seconds after which it no longer matters what a finger did.
      FORGOTTEN = 1.0

      # How many ways through the tab to keep at each moment.
      BEAM = 24

      # Where a finger played last, and when.
      class Played
        extend T::Sig

        T::Sig::WithoutRuntime.sig { returns(Integer) }
        attr_reader :string

        T::Sig::WithoutRuntime.sig { returns(Float) }
        attr_reader :time

        T::Sig::WithoutRuntime.sig { params(string: Integer, time: Float).void }
        def initialize(string:, time:)
          @string = string
          @time = time
        end
      end

      class Path
        extend T::Sig

        T::Sig::WithoutRuntime.sig { returns(Float) }
        attr_reader :total

        T::Sig::WithoutRuntime.sig { returns(Float) }
        attr_reader :cost

        T::Sig::WithoutRuntime.sig { returns(Grasp) }
        attr_reader :grasp

        T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, Played]) }
        attr_reader :last

        T::Sig::WithoutRuntime.sig { returns(T.nilable(Path)) }
        attr_reader :previous

        T::Sig::WithoutRuntime.sig {
          params(total: Float, cost: Float, grasp: Grasp, last: T::Hash[Integer, Played], previous: T.nilable(Path))
            .void
        }
        def initialize(total:, cost:, grasp:, last:, previous: nil)
          @total = total
          @cost = cost
          @grasp = grasp
          @last = last
          @previous = previous
        end
      end

      # What a path would be: what the moment costs, its grasp and where it comes from.
      Way = T.type_alias { [Float, Grasp, T.nilable(Path)] }

      # One moment: which finger plays each string, and what it costs.
      class Pluck
        extend T::Sig

        T::Sig::WithoutRuntime.sig { returns(Grasp) }
        attr_reader :grasp

        T::Sig::WithoutRuntime.sig { returns(Float) }
        attr_reader :cost

        T::Sig::WithoutRuntime.sig { params(grasp: Grasp, cost: Float).void }
        def initialize(grasp:, cost:)
          @grasp = grasp
          @cost = cost
        end

        # Such as "p" or "m", for a string. Nothing for a note that the left hand slurs.
        T::Sig::WithoutRuntime.sig { params(string: Integer).returns(String) }
        def finger(string) = grasp[string]&.then { |finger| FINGERS[finger] }.to_s
      end

      T::Sig::WithoutRuntime.sig { params(weights: T::Hash[Symbol, Float]).void }
      def initialize(weights = WEIGHTS)
        @weights = weights
        @holding = T.let({}.compare_by_identity, T::Hash[Grasp, Float])
        @grasps = T.let({}, T::Hash[T::Array[Integer], T::Array[Grasp]])
      end

      # A pluck for each step. tremolo is the pattern for that. The hand rests while the other one slurs.
      T::Sig::WithoutRuntime.sig do
        params(steps: T::Array[Step], clock: Songs::Clock, tremolo: String, slurs: T::Set[Strike])
          .returns(T::Array[Pluck])
      end
      def call(steps, clock:, tremolo: "pami", slurs: Set.new)
        struck = steps.select { |step| plucked(step, slurs:).any? }
        moments = struck.map { |step| [plucked(step, slurs:), clock.seconds_at(step.tick)] }
        plucks = through(moments, known: known(struck, clock:, pattern: tremolo))
        by_step = {}.compare_by_identity.merge!(struck.zip(plucks).to_h)
        steps.map { |step| by_step[step] || Pluck.new(grasp: {}, cost: 0.0) }
      end

      # The same for strings and seconds. known has the grasps that are settled, by their place
      # among the moments.
      T::Sig::WithoutRuntime.sig do
        params(moments: T::Array[[T::Array[Integer], Float]], known: T::Hash[Integer, Grasp])
          .returns(T::Array[Pluck])
      end
      def through(moments, known: {})
        paths = T.let([], T::Array[Path])
        moments.each_with_index do |(strings, time), index|
          options = known.key?(index) ? [known.fetch(index)] : grasps(strings)
          froms = paths.empty? ? [nil] : paths
          ways = froms.product(options).map { |path, grasp| [cost_of(path, grasp:, time:), grasp, path] }
          paths = best(ways).map { |way| path_of(way, time:) }
        end

        plucks_of(paths.min_by(&:total))
      end

      private

      # The strings of a step without those that are slurred.
      T::Sig::WithoutRuntime.sig { params(step: Step, slurs: T::Set[Strike]).returns(T::Array[Integer]) }
      def plucked(step, slurs:)
        return step.shape.strings.sort if slurs.empty?

        step.shape.places.reject { |place| slurs.include?([step.tick, place.first]) }.map { |place| place[1] }.sort
      end

      # Tremolo keeps to its pattern, whichever strings it is on.
      T::Sig::WithoutRuntime.sig do
        params(steps: T::Array[Step], clock: Songs::Clock, pattern: String)
          .returns(T::Hash[Integer, Grasp])
      end
      def known(steps, clock:, pattern:)
        fingers = pattern.chars.map { |letter| T.must(FINGERS.index(letter)) }
        at = steps.each_with_index.to_h { |step, index| [step.tick, index] }
        Patterns.tremolo(steps, clock:).each_with_object({}) do |group, found|
          group.zip(fingers) do |step, finger|
            found[at.fetch(step.tick)] = {T.must(step.shape.strings.first) => T.must(finger)}
          end
        end
      end

      T::Sig::WithoutRuntime.sig { params(name: Symbol).returns(Float) }
      def weight(name) = @weights.fetch(name)

      # Of the paths that end alike only the cheapest stays. They may differ in which fingers are tired, so another could
      # have turned out better. In 38 fingered scores that mattered in 7, for less than half a percent of the price.
      T::Sig::WithoutRuntime.sig { params(ways: T::Array[Way]).returns(T::Array[Way]) }
      def best(ways)
        Common::Sorting
          .stable_sort_by(ways) { |cost, _, path| (path&.total || 0.0) + cost }
          .uniq { |_, grasp, _| grasp }
          .first(BEAM)
      end

      T::Sig::WithoutRuntime.sig { params(path: T.nilable(Path)).returns(T::Array[Pluck]) }
      def plucks_of(path)
        now = T.let(path, T.nilable(Path))
        found = T.let([], T::Array[Pluck])
        while now
          found << Pluck.new(grasp: now.grasp, cost: now.cost)
          now = now.previous
        end

        found.reverse
      end

      # Every way to pluck these strings together: higher strings with fingers further from the
      # thumb. The thumb may sweep over the lowest few.
      T::Sig::WithoutRuntime.sig { params(strings: T::Array[Integer]).returns(T::Array[Grasp]) }
      def grasps(strings)
        @grasps[strings] ||= (0..strings.size)
          .flat_map { |swept|
            thumb = strings.first(swept).to_h { |string| [string, THUMB] }
            rest = strings.drop(swept)
            next [] if rest.size > RING || (swept > 1 && gaps?(strings.first(swept)))

            (THUMB + 1..RING).to_a.combination(rest.size).map { |fingers| thumb.merge(rest.zip(fingers).to_h) }
          }
          .then { |found| found.empty? ? [strings.to_h { |string| [string, THUMB] }] : found }
      end

      T::Sig::WithoutRuntime.sig { params(strings: T::Array[Integer]).returns(T::Boolean) }
      def gaps?(strings) = Common::Neighbors.in(strings).any? { |low, high| high - low > 1 }

      T::Sig::WithoutRuntime.sig { params(path: T.nilable(Path), grasp: Grasp, time: Float).returns(Float) }
      def cost_of(path, grasp:, time:)
        cost = holding(grasp)
        return cost unless path

        latest = T.must(path.last.each_value.map(&:time).max)
        return cost if time - latest > FORGOTTEN

        moves = grasp.sum(0.0) { |string, finger| moving(finger, time:, last: path.last, latest:) }
        cost += grasp.size > 1 && grasp == path.grasp ? weight(:block) * moves : moves
        cost + crossing(grasp, before: path.grasp)
      end

      T::Sig::WithoutRuntime.sig { params(way: Way, time: Float).returns(Path) }
      def path_of(way, time:)
        cost, grasp, previous = way
        played = grasp.to_h { |string, finger| [finger, Played.new(string:, time:)] }
        last = (previous&.last || {}).merge(played)
        Path.new(total: (previous&.total || 0.0) + cost, cost:, grasp:, last:, previous:)
      end

      # What a grasp costs by itself.
      T::Sig::WithoutRuntime.sig { params(grasp: Grasp).returns(Float) }
      def holding(grasp) = @holding[grasp] ||= price_of(grasp)

      T::Sig::WithoutRuntime.sig { params(grasp: Grasp).returns(Float) }
      def price_of(grasp)
        thumbs = grasp.count { |_, finger| finger == THUMB }
        cost = weight(:sweep) * [thumbs - 1, 0].max
        cost +
          grasp.sum(0.0) { |string, finger|
            if finger == THUMB
              weight(:thumb_high) * [string - THUMB_STRING, 0].max
            else
              low = weight(:finger_low) * [THUMB_STRING + 1 - string, 0].max
              low + weight(:away) * (string - T.must(HOME[finger])).abs + (finger == RING ? weight(:ring) : 0)
            end
          }
      end

      # What it costs a finger to be there in time. latest is when any finger last played.
      T::Sig::WithoutRuntime.sig do
        params(finger: Integer, time: Float, last: T::Hash[Integer, Played], latest: Float)
          .returns(Float)
      end
      def moving(finger, time:, last:, latest:)
        played = last[finger] or return 0.0
        gap = time - played.time
        return 0.0 if gap > FORGOTTEN

        again = latest == played.time ? weight(finger == THUMB ? :thumb_again : :again) : 0.0
        again + weight(:rushed) * [READY / [gap, SHORTEST].max - 1, 0].max
      end

      # What it costs to play above the last finger with one nearer the thumb, or the other way
      # around.
      T::Sig::WithoutRuntime.sig { params(grasp: Grasp, before: Grasp).returns(Float) }
      def crossing(grasp, before:)
        crossed = grasp.sum { |string, finger|
          before.count { |old_string, old_finger|
            finger != old_finger && string != old_string && (string > old_string) != (finger > old_finger)
          }
        }
        weight(:crossed) * crossed
      end
    end
  end
end
