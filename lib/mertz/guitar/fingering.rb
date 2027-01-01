# typed: strict
# frozen_string_literal: true

module Mertz
  module Guitar
    # Gives every fretted note a finger, with the whole piece in mind.
    #
    # Solver fingers each chord by itself, so that a finger could be asked to press a new note while the last one that
    # it pressed was still written to sound. Here a finger that holds a note stays on it, and the others play what
    # comes. The hand moves as little as it can, no finger hops to another string when a free one is nearer, and a place
    # that is played again gets the same finger. A note is let go early only if no hand could hold it, and the tune last
    # of all.
    class Fingering
      extend T::Sig

      # How many ways to keep at each moment for each place where its notes can be, and how many of those and of their
      # fingers to try. The best forty of all were often the same places with other fingers, and then nothing was left when
      # a jump came.
      KEPT = 6
      SHAPES = 6
      WAYS = 14

      # What it costs to move the hand, for the move and for each fret.
      MOVE = 1.0
      PER_FRET = 0.6

      # A finger that jumps to another string, or slides along one, within so many seconds. With no time at all it costs
      # twice as much.
      JUMP = 2.5
      SLIDE = 1.0
      SOON = 0.6

      # Another finger on a place than the last time.
      SWAP = 2.0
      REMEMBERED = 2.0

      # Letting go of a note, and each second that is lost of it.
      LET_GO = 1.0
      TUNE = 12.0
      BASS = 5.0
      OTHER = 3.0

      # Seconds in which a move costs twice as much, and the most that hurry makes of it.
      QUICK = 0.25
      MOST_HURRY = 3.0

      # A move for which there is less time than people get for it, as Haste counts it.
      RUSHED = 40.0

      # A jump that no hand makes in the time, which is worse than any of the above.
      TOO_FAR = 80.0

      # The places that the solver chose are kept if others are hardly better.
      ELSEWHERE = 1.0

      # What a finger did last: where it was, and when it was put there.
      Spot = T.type_alias { [Integer, Integer, Integer] }

      class Path
        extend T::Sig

        T::Sig::WithoutRuntime.sig { returns(Float) }
        attr_reader :total

        T::Sig::WithoutRuntime.sig { returns(T::Array[Held]) }
        attr_reader :holding

        T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, Spot]) }
        attr_reader :spots

        # The last note of each string.
        T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, Held]) }
        attr_reader :strings

        T::Sig::WithoutRuntime.sig { returns(T.nilable(Integer)) }
        attr_reader :seat

        T::Sig::WithoutRuntime.sig { returns(Integer) }
        attr_reader :at

        T::Sig::WithoutRuntime.sig { returns(T.nilable(Path)) }
        attr_reader :previous

        T::Sig::WithoutRuntime.sig { returns(T.nilable(Hand::Shape)) }
        attr_reader :shape

        # The last chord with a finger in it, and the fret where the solver would have the hand then.
        T::Sig::WithoutRuntime.sig { returns(T.nilable(Hand::Shape)) }
        attr_reader :grip

        T::Sig::WithoutRuntime.sig { returns(T.nilable(Integer)) }
        attr_reader :hand

        # Notes that end now, though they were written longer.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Held]) }
        attr_reader :cut

        T::Sig::WithoutRuntime.sig {
          params(
            total: Float,
            holding: T::Array[Held],
            spots: T::Hash[Integer, Spot],
            strings: T::Hash[Integer, Held],
            seat: T.nilable(Integer),
            at: Integer,
            previous: T.nilable(Path),
            shape: T.nilable(Hand::Shape),
            grip: T.nilable(Hand::Shape),
            hand: T.nilable(Integer),
            cut: T::Array[Held]
          )
            .void
        }
        def initialize(
          total: 0.0,
          holding: [],
          spots: {},
          strings: {},
          seat: nil,
          at: 0,
          previous: nil,
          shape: nil,
          grip: nil,
          hand: nil,
          cut: []
        )
          @total = total
          @holding = holding
          @spots = spots
          @strings = strings
          @seat = seat
          @at = at
          @previous = previous
          @shape = shape
          @grip = grip
          @hand = hand
          @cut = cut
        end
      end

      # A shape for a chord, what it costs more than the one that the solver chose, its open strings, and the ways to
      # put fingers on it.
      class Option < T::Struct
        const :shape, Hand::Shape
        const :price, Float
        const :open, T::Array[Integer]
        const :ways, T::Array[T::Array[Held]]
      end

      # What a path costs with one more chord. There are thousands of these for each chord, and only the few dozen that
      # stay become paths.
      class Arrival
        extend T::Sig

        T::Sig::WithoutRuntime.sig { returns(Path) }
        attr_reader :path

        T::Sig::WithoutRuntime.sig { returns(Hand::Shape) }
        attr_reader :shape

        T::Sig::WithoutRuntime.sig { returns(T::Array[Held]) }
        attr_reader :fingers

        T::Sig::WithoutRuntime.sig { returns(Float) }
        attr_reader :total

        T::Sig::WithoutRuntime.sig { returns(T::Array[Held]) }
        attr_reader :holding

        T::Sig::WithoutRuntime.sig { returns(T::Array[Held]) }
        attr_reader :cut

        T::Sig::WithoutRuntime.sig { returns(T.nilable(Integer)) }
        attr_reader :seat

        T::Sig::WithoutRuntime.sig { returns(T.nilable(Integer)) }
        attr_reader :hand

        T::Sig::WithoutRuntime.sig {
          params(
            path: Path,
            shape: Hand::Shape,
            fingers: T::Array[Held],
            total: Float,
            holding: T::Array[Held],
            cut: T::Array[Held],
            seat: T.nilable(Integer),
            hand: T.nilable(Integer)
          )
            .void
        }
        def initialize(path:, shape:, fingers:, total:, holding:, cut:, seat: nil, hand: nil)
          @path = path
          @shape = shape
          @fingers = fingers
          @total = total
          @holding = holding
          @cut = cut
          @seat = seat
          @hand = hand
        end
      end

      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, stay: T::Boolean).returns(Tabs::Tab) }
      def self.of(tab, stay: false) = new(tab, stay:).call

      # stay keeps every note on the string that it is on.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, stay: T::Boolean).void }
      def initialize(tab, stay: false)
        @tab = tab
        @stay = stay
        @tuning = T.let(tab.tuning, T::Array[Integer])
        @ways = T.let({}, T::Hash[T::Array[Place], T::Array[T::Array[[Place, Integer]]]])
      end

      T::Sig::WithoutRuntime.sig { returns(Tabs::Tab) }
      def call
        steps = @tab.steps
        paths = steps.each_with_index.reduce([Path.new]) { |found, (step, index)|
          advance(found, step:, following: steps[index + 1])
        }
        @tab.replaced(written(T.must(paths.min_by(&:total)))).slurred(fingers: true)
      end

      private

      T::Sig::WithoutRuntime.sig {
        params(paths: T::Array[Path], step: Step, following: T.nilable(Step)).returns(T::Array[Path])
      }
      def advance(paths, step:, following:)
        options = options_for(step)
        found = paths.flat_map { |path| options.flat_map { |option| arrivals(path, option:, tick: step.tick) } }
        kept = if slurs_on?(step, following:)
          cheapest(found) { |arrival| [arrival.shape.places, arrival.fingers.map(&:finger)] }
        else
          cheapest(found, kinds: options.size) { |arrival| arrival.shape.places }
        end

        kept.map { |arrival| arrived(arrival, step:) }
      end

      # Whether the next note may be slurred from this one. Then it matters which finger is on it.
      T::Sig::WithoutRuntime.sig { params(step: Step, following: T.nilable(Step)).returns(T::Boolean) }
      def slurs_on?(step, following:)
        return false if following.nil? || @tab.markings.lead.empty?

        Slurs.joins?(from: step.shape, to: following.shape, seconds: seconds(step.tick, following.tick))
      end

      # A few of each kind, without those that go on like a cheaper one. The block says of what kind one is. It stops once
      # every kind has enough, if anybody knows how many there are.
      T::Sig::WithoutRuntime.sig {
        params(
          found: T::Array[Arrival],
          kinds: T.nilable(Integer),
          kind: T.proc.params(arrival: Arrival).returns(T::Array[T.untyped])
        )
          .returns(T::Array[Arrival])
      }
      def cheapest(found, kinds: nil, &kind)
        seen = T.let(Set.new, T::Set[T::Array[T.untyped]])
        kept = T.let({}, T::Hash[T::Array[T.untyped], T::Array[Arrival]])
        found.sort_by(&:total).each do |arrival|
          next unless seen.add?(hand_of(arrival))

          same = kept[kind.call(arrival)] ||= []
          same << arrival if same.size < KEPT
          break if kept.size == kinds && kept.values.all? { |some| some.size == KEPT }
        end

        kept.values.flatten(1)
      end

      # Two arrivals that agree in this go on alike.
      T::Sig::WithoutRuntime.sig { params(arrival: Arrival).returns(T::Array[T.untyped]) }
      def hand_of(arrival)
        holding = arrival.holding.map { |one| [one.finger, one.string, one.fret] }
        spots = arrival.path.spots.transform_values { |spot| spot.first(2) }
        arrival.fingers.each { |one| spots[one.finger] = [one.string, one.fret] }
        [holding, arrival.seat, spots]
      end

      T::Sig::WithoutRuntime.sig { params(step: Step).returns(T::Array[Option]) }
      def options_for(step)
        shapes_for(step).map { |shape, price|
          Option.new(
            shape:,
            price:,
            open: open_strings(shape),
            ways: ways(shape.places).map { |way| held(way, step:) }
          )
        }
      end

      # The places to try for a chord, with what each costs more than the one that the solver chose.
      T::Sig::WithoutRuntime.sig { params(step: Step).returns(T::Array[[Hand::Shape, Float]]) }
      def shapes_for(step)
        own = [step.shape, 0.0]
        fixed = @stay ||
          @tab.result.capo.positive? ||
          step.shape.pitches.any? { |pitch| @tab.markings.harmonics.include?([step.tick, pitch]) }
        return [own] if fixed

        others = Hand.fitted.shapes_for(step.shape.pitches.sort, tuning: @tuning).first(SHAPES)
        base = T.must([step.shape.cost, *others.map(&:cost)].min)
        others = others.reject { |shape| shape.places.sort == step.shape.places.sort }
        [own, *others.map { |shape| [shape, ELSEWHERE + shape.cost - base] }]
      end

      # The easiest ways to finger a chord by itself.
      T::Sig::WithoutRuntime.sig { params(places: T::Array[Place]).returns(T::Array[T::Array[[Place, Integer]]]) }
      def ways(places)
        @ways[places] ||= begin
          fretted, open = places.partition { |place| place.last.positive? }
          strings = open.map { |place| place[1] }
          found = Grasp.ways(fretted).map { |way| [way, way.map { |place, finger| finger_on(place, finger:) }] }
          fit = found.select { |_, fingers| Grasp.holds?(fingers, open: strings) }
          # What no hand can hold with ease, the easiest way will have to do.
          fit = found if fit.empty?
          fit.sort_by { |_, fingers| Grasp.cost(fingers) }.first(WAYS).map(&:first)
        end
      end

      T::Sig::WithoutRuntime.sig { params(place: Place, finger: Integer, stop: Integer, worth: Float).returns(Held) }
      def finger_on(place, finger:, stop: 0, worth: OTHER)
        Held.new(finger:, pitch: place[0], string: place[1], fret: place[2], stop:, worth:)
      end

      T::Sig::WithoutRuntime.sig { params(way: T::Array[[Place, Integer]], step: Step).returns(T::Array[Held]) }
      def held(way, step:)
        way.map { |place, finger|
          finger_on(place, finger:, stop: step.ends.fetch(place[0]), worth: worth_of(place, step:))
        }
      end

      T::Sig::WithoutRuntime.sig { params(place: Place, step: Step).returns(Float) }
      def worth_of(place, step:)
        return TUNE if place[0] == @tab.markings.lead[step.tick]

        place[1] < BASS_STRINGS ? BASS : OTHER
      end

      # Every way to finger a chord in one shape after a path. What depends on the shape alone is only asked once.
      T::Sig::WithoutRuntime.sig { params(path: Path, option: Option, tick: Integer).returns(T::Array[Arrival]) }
      def arrivals(path, option:, tick:)
        shape = option.shape
        still, choked = sounding(path, shape:, tick:), choked(path, shape:, tick:)
        hand, rush, slurred = rushed(path, shape:, tick:)
        before = path.total + option.price + rush
        option.ways.map do |fingers|
          kept, cut = keep(still, fingers:, open: option.open)
          holding = kept + fingers
          cut += muted(path, holding:, shape:, tick:)
          seat = holding.empty? ? path.seat : Grasp.seat(holding, before: path.seat)
          total = before + lost(cut + choked, tick:) + moved(path, seat:, tick:)
          total += Grasp.cost(holding) + fingers.sum(0.0) { |one| hop(path, one:, tick:) }
          total += RUSHED if slurred && !slurs?(path, fingers:)
          Arrival.new(path:, shape:, fingers:, total:, holding:, cut:, seat:, hand:)
        end
      end

      # The path that it becomes.
      T::Sig::WithoutRuntime.sig { params(arrival: Arrival, step: Step).returns(Path) }
      def arrived(arrival, step:)
        path, shape, fingers, cut = arrival.path, arrival.shape, arrival.fingers, arrival.cut
        Path.new(
          previous: path,
          shape: printed(shape, fingers:),
          total: arrival.total,
          holding: arrival.holding,
          cut:,
          seat: arrival.seat,
          hand: arrival.hand,
          strings: path.strings.reject { |_, one| cut.include?(one) }.merge(struck(step, shape:, fingers:)),
          **touched(path, tick: step.tick, shape:, fingers:)
        )
      end

      # String => what is struck there, with a finger or without.
      T::Sig::WithoutRuntime.sig {
        params(step: Step, shape: Hand::Shape, fingers: T::Array[Held])
          .returns(T::Hash[Integer, Held])
      }
      def struck(step, shape:, fingers:)
        own = fingers.to_h { |one| [one.string, one] }
        shape.places.to_h { |place|
          [
            place[1],
            own[place[1]] || finger_on(place, finger: 0, stop: step.ends.fetch(place[0]), worth: worth_of(place, step:))
          ]
        }
      end

      # What still sounded on the strings that are struck now.
      T::Sig::WithoutRuntime.sig { params(path: Path, shape: Hand::Shape, tick: Integer).returns(T::Array[Held]) }
      def choked(path, shape:, tick:)
        shape.strings.filter_map { |string| path.strings[string] }.select { |one| one.stop > tick }
      end

      # Where the fingers were last, and when, and the last chord that had one in it.
      T::Sig::WithoutRuntime.sig {
        params(path: Path, tick: Integer, shape: Hand::Shape, fingers: T::Array[Held])
          .returns(T::Hash[Symbol, T.untyped])
      }
      def touched(path, tick:, shape:, fingers:)
        return {spots: path.spots, at: path.at, grip: path.grip} if fingers.empty?

        now = fingers.to_h { |one| [one.finger, [one.string, one.fret, tick]] }
        {spots: path.spots.merge(now), at: tick, grip: shape}
      end

      # What still sounds when a chord is struck: all that is written to, on strings that it leaves alone.
      T::Sig::WithoutRuntime.sig { params(path: Path, shape: Hand::Shape, tick: Integer).returns(T::Array[Held]) }
      def sounding(path, shape:, tick:)
        path.holding.select { |one| one.stop > tick && !shape.strings.include?(one.string) }
      end

      T::Sig::WithoutRuntime.sig { params(shape: Hand::Shape).returns(T::Array[Integer]) }
      def open_strings(shape) = shape.places.filter_map { |place| place[1] if place[2].zero? }

      # What the hand goes on holding, and what it has to let go. The notes that are worth the least go first.
      T::Sig::WithoutRuntime.sig {
        params(still: T::Array[Held], fingers: T::Array[Held], open: T::Array[Integer])
          .returns([T::Array[Held], T::Array[Held]])
      }
      def keep(still, fingers:, open:)
        return [still, []] if still.empty?

        kept = []
        still.sort_by { |one| [-one.worth, -one.stop] }.each do |one|
          kept << one if Grasp.holds?([*kept, one, *fingers], open:)
        end

        [kept, still - kept]
      end

      # Open strings that still sounded, and that a barre comes down on.
      T::Sig::WithoutRuntime.sig {
        params(path: Path, holding: T::Array[Held], shape: Hand::Shape, tick: Integer).returns(T::Array[Held])
      }
      def muted(path, holding:, shape:, tick:)
        return [] if holding.count { |one| one.finger == 1 } < 2

        path.strings.values.select { |one|
          one.finger.zero? &&
            one.stop > tick &&
            !shape.strings.include?(one.string) &&
            Grasp.mutes?(holding, strings: [one.string])
        }
      end

      T::Sig::WithoutRuntime.sig { params(cut: T::Array[Held], tick: Integer).returns(Float) }
      def lost(cut, tick:)
        cut.sum(0.0) { |one| LET_GO + one.worth * [seconds(tick, one.stop), 1.0].min }
      end

      T::Sig::WithoutRuntime.sig { params(path: Path, seat: T.nilable(Integer), tick: Integer).returns(Float) }
      def moved(path, seat:, tick:)
        before = path.seat
        return 0.0 if before.nil? || seat.nil? || before == seat

        (MOVE + PER_FRET * (seat - before).abs) *
          [1 + QUICK / [seconds(path.at, tick), QUICK / MOST_HURRY].max, MOST_HURRY].min
      end

      # Whether the fingers can slur into a note from the last one on its string.
      T::Sig::WithoutRuntime.sig { params(path: Path, fingers: T::Array[Held]).returns(T::Boolean) }
      def slurs?(path, fingers:)
        fingers.all? { |one|
          before = path.strings[one.string]
          before.nil? || before.finger.zero? || (before.finger <=> one.finger) == (before.fret <=> one.fret)
        }
      end

      # Where the hand is after a chord, what it costs if that comes too soon, and whether only a slur gets it there in
      # time.
      T::Sig::WithoutRuntime.sig {
        params(path: Path, shape: Hand::Shape, tick: Integer)
          .returns([T.nilable(Integer), Float, T::Boolean])
      }
      def rushed(path, shape:, tick:)
        from = path.grip
        return [path.hand, 0.0, false] unless shape.hand
        return [shape.hand, 0.0, false] unless from

        landed, = Hand.yardstick.move(path.hand, shape:)
        frets = (landed.to_i - path.hand.to_i).abs
        time = seconds(path.at, tick)
        soon = Haste.too_fast?(from:, to: shape, frets:, seconds: time)
        far = Haste.too_far?(Haste.gap(from: from.frets, to: shape.frets), ticks: tick - path.at, seconds: time)
        slurred = soon && joins?(path, from:, to: shape, time:)
        [landed, (soon && !slurred ? RUSHED : 0.0) + (far ? TOO_FAR : 0.0), slurred]
      end

      # Without a tune that is known nothing is slurred but what came with slurs. What the hand can't hold with the
      # note it lets go anyway.
      T::Sig::WithoutRuntime.sig {
        params(path: Path, from: Hand::Shape, to: Hand::Shape, time: Float).returns(T::Boolean)
      }
      def joins?(path, from:, to:, time:)
        return false if @tab.markings.lead.empty? || from.places != path.shape&.places

        Slurs.joins?(from:, to:, seconds: time)
      end

      # What it costs that this finger was somewhere else just now, or that another one played this place.
      T::Sig::WithoutRuntime.sig { params(path: Path, one: Held, tick: Integer).returns(Float) }
      def hop(path, one:, tick:)
        other = path.spots.find { |finger, spot| finger != one.finger && there?(spot, one:) }
        swap = other && seconds(other.last[2], tick) < REMEMBERED ? SWAP : 0.0
        spot = path.spots[one.finger]
        since = spot ? seconds(spot[2], tick) : SOON
        return swap if spot.nil? || there?(spot, one:) || since >= SOON

        swap + (2 - since / SOON) * (spot[0] == one.string ? SLIDE : JUMP)
      end

      T::Sig::WithoutRuntime.sig { params(spot: Spot, one: Held).returns(T::Boolean) }
      def there?(spot, one:) = spot[0] == one.string && spot[1] == one.fret

      T::Sig::WithoutRuntime.sig { params(from: Integer, to: Integer).returns(Float) }
      def seconds(from, to) = @tab.clock.seconds_at(to) - @tab.clock.seconds_at(from)

      T::Sig::WithoutRuntime.sig { params(shape: Hand::Shape, fingers: T::Array[Held]).returns(Hand::Shape) }
      def printed(shape, fingers:)
        first = fingers.count { |one| one.finger == 1 }
        barre = first > 1 ? STRINGS - T.must(fingers.select { |one| one.finger == 1 }.map(&:string).min) : 0
        Hand::Shape.new(
          places: shape.places,
          cost: shape.cost,
          fingers: fingers.to_h { |one| [one.string, one.finger] },
          barre:
        )
      end

      # The steps again, with these fingers, and with the notes that had to end earlier.
      T::Sig::WithoutRuntime.sig { params(path: Path).returns(T::Array[Step]) }
      def written(path)
        way = T.let([], T::Array[Path])
        while (before = path.previous)
          way.unshift(path)
          path = before
        end

        ends = @tab.steps.map { |step| step.ends.dup }
        shorten(ends, way:)
        @tab.steps.zip(way, ends).map { |step, one, until_when|
          Step.new(tick: step.tick, ends: T.must(until_when), shape: T.must(T.must(one).shape), cost: step.cost)
        }
      end

      # Ends notes where the hand lets go of them, and where their string is struck again.
      T::Sig::WithoutRuntime.sig { params(ends: T::Array[T::Hash[Integer, Integer]], way: T::Array[Path]).void }
      def shorten(ends, way:)
        last = T.let({}, T::Hash[Integer, [T::Hash[Integer, Integer], Integer]])
        @tab.steps.zip(way, ends) do |step, path, own|
          places = T.must(T.must(path).shape).places
          [*T.must(path).cut.map(&:string), *places.map { |place| place[1] }].each do |string|
            until_when, pitch = last[string] || next
            until_when[pitch] = [until_when.fetch(pitch), step.tick].min
          end

          places.each { |pitch, string, _| last[string] = [T.must(own), pitch] }
        end
      end
    end
  end
end
