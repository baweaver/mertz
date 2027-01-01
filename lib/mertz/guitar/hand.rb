# typed: strict
# frozen_string_literal: true

require "json"

module Mertz
  module Guitar
    # The left hand: which chords it can hold, how awkward each is, and what it
    # costs to move from one to the next. The weights say what it finds hard.
    class Hand
      extend T::Sig

      # Classical guitar scale length.
      SCALE_MM = 650
      MAX_FRET = 19
      FINGERS = 4

      # Frets a hand covers without moving.
      POSITION = 4

      # Millimeters from the first to the little finger.
      MAX_SPAN = 100

      # How many to keep for one chord.
      MOST_SHAPES = 40

      # Millimeters from the nut to each fret.
      FRET_MM = T.let(
        (0..3 * OCTAVE).map { |fret| SCALE_MM * (1 - 0.5 ** fret.fdiv(OCTAVE)) }.freeze,
        T::Array[Float]
      )

      DEFAULT_WEIGHTS = T.let(
        {
          # Per fretting finger.
          finger: 0.25,
          # Holding a barre.
          barre: 1.6,
          half_barre: 0.8,
          # Per SPAN_UNIT of hand spread beyond a relaxed one.
          span: 1.0,
          # Per fret above the 7th.
          high_fret: 0.12,
          # Per fret above the 12th, past the neck joint.
          body: 0.6,
          # Per note per fret above the 5th: stay near the nut.
          position: 0.15,
          # Per note per fret above the 14th: only when needed.
          above_14: 2.5,
          # Per note per fret above the 4th on the three bass strings.
          high_bass: 0.0,
          # Open string while the hand is up the neck.
          open_high: 0.0,
          # Per fret the hand sits away from first position.
          hand_height: 0.0,
          # Open strings are free.
          open_bonus: 0.15,
          # Skipped string inside a chord.
          muted_gap: 0.35,
          # Moving the hand out of its four-fret position.
          leave_position: 6.0,
          # ... plus this for each fret it travels
          per_fret_moved: 1.0,
          # ... and, for each finger after the first that has to land with it, this for
          # each fret beyond the first, at an unhurried speed.
          chord_jump: 0.5,
          # A stretch or jump no hand can make in the time there is.
          reach: 40.0,
          # A move for which there is less time than people get for it.
          haste: 12.0,
          # Little finger reaching one fret past the position.
          stretch: 1.0,
          # Multiplies the cost of chords that need too many fingers.
          grip: 1.0,
          # Using the string that is still holding a tune note.
          silence_tune: 14.0,
          # Raising a note an octave to stay in position.
          octave: 8.0,
          # Lowering one: it flattens climbs, so it must earn it.
          octave_down: 24.0,
          # One finger jumping strings.
          hop: 0.5,
          # Silencing a note that should still ring.
          cut: 0.9
        }.freeze,
        T::Hash[Symbol, Float]
      )

      # What is different when grading.
      GRADING_WEIGHTS = T.let(
        {
          haste: 0.0,
          hand_height: 0.1,
          leave_position: 3.0,
          stretch: 2.0,
          above_14: 0.6,
          high_fret: 0.0,
          position: 0.0,
          muted_gap: 0.0
        }.freeze,
        T::Hash[Symbol, Float]
      )

      # The frets that the weights above are counted from.
      HIGH_FRET = 7
      LOW_POSITION = 5
      LAST_EASY_FRET = 14
      LOW_FRET = 4

      # In millimeters.
      RELAXED_SPAN = 60
      SPAN_UNIT = 30

      # How far neighboring fingers can stretch, in millimeters.
      STRETCH_PER_FINGER = 45
      STRETCH_SLACK = 10

      # What makes a grip awkward beyond its stretch.
      ALL_FINGERS = 7
      ANY_BARRE = 6

      # Three fingers or more over WIDE_SPREAD frets.
      SPREAD_FINGERS = 4
      WIDE_SPREAD = 3

      # MANY_NOTES stopped notes or more
      MANY_STOPPED = 4
      MANY_NOTES = 5
      SMALLEST_CHORD = 3

      # In strings. Fewer make a half barre.
      WHOLE_BARRE = 5

      # Less time makes a move harder, up to four times as hard.

      # Seconds that double the cost of a move.
      MOVE_TIME = 0.25
      SHORTEST_TIME = 0.03
      MOST_HURRY = 3.0
      MOST_HURRIED_MOVE = 2.0

      # Seconds for a chord to jump without rushing, and the least that is counted.
      UNHURRIED_JUMP = 0.5
      FASTEST_JUMP = 0.1

      # Jumps that can't be made in the time: up to so many seconds, and the frets that
      # are too many.
      STRETCH_TIME = 0.55
      JUMP_TIME = 0.3
      QUICK_JUMP_TIME = 0.17
      JUMP = 4
      QUICK_JUMP = 3

      # The share of the hop weight for each string a finger crosses.
      HOP_SHARE = 0.15

      # The share of the cut weight for each note a far shift silences.
      FAR_CUT_SHARE = 0.5

      # In frets.
      FAR_SHIFT = 2

      # One way to fret a chord. hand is the index finger's fret, or nil when every
      # string is open. fingers says which finger is on each string. barre is how many
      # strings the first finger lies across, or 0.
      class Shape
        extend T::Sig

        # Types with a name are made once, and not anew for each of thousands of shapes.
        Numbers = T.type_alias { T::Array[Integer] }
        Fret = T.type_alias { T.nilable(Integer) }

        T::Sig::WithoutRuntime.sig { returns(T::Array[Place]) }
        attr_reader :places

        T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, Integer]) }
        attr_reader :fingers

        T::Sig::WithoutRuntime.sig { returns(Integer) }
        attr_reader :barre

        T::Sig::WithoutRuntime.sig { returns(T.nilable(Integer)) }
        attr_reader :hand

        T::Sig::WithoutRuntime.sig { returns(Float) }
        attr_reader :cost

        # Without the open strings.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
        attr_reader :frets

        T::Sig::WithoutRuntime.sig { returns(T.nilable(Integer)) }
        attr_reader :lowest

        T::Sig::WithoutRuntime.sig { returns(T.nilable(Integer)) }
        attr_reader :highest

        T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
        attr_reader :strings

        T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
        attr_reader :pitches

        T::Sig::WithoutRuntime.sig do
          params(
            places: T::Array[Place],
            cost: Float,
            fingers: T::Hash[Integer, Integer],
            barre: Integer
          )
            .void
        end
        def initialize(places:, cost:, fingers: {}, barre: 0)
          @places = places
          @cost = cost
          @fingers = fingers
          @barre = barre
          @pitches = T.let(places.map { |pitch, _, _| pitch }, Numbers, checked: false)
          @strings = T.let(places.map { |_, string, _| string }, Numbers, checked: false)
          @frets = T.let(places.map { |_, _, fret| fret }.select(&:positive?), Numbers, checked: false)
          @lowest = T.let(@frets.min, Fret, checked: false)
          @highest = T.let(@frets.max, Fret, checked: false)
          @hand = T.let(@lowest, Fret, checked: false)
        end

        # Whether a hand in this position can reach every note.
        T::Sig::WithoutRuntime.sig { params(position: Integer).returns(T::Boolean) }
        def within?(position)
          frets.all? { |fret| fret.between?(position, position + POSITION - 1) }
        end
      end

      # What is left of a chord when a hand can't hold all of it.
      class Playable < T::Struct
        const :pitches, T::Array[Integer]
        const :shapes, T::Array[Shape]
        const :dropped, T::Array[Integer]
      end

      class << self
        extend T::Sig

        # The hand to use for arranging, with weights fitted to Mertz's guitar music.
        T::Sig::WithoutRuntime.sig { returns(Hand) }
        def fitted
          @fitted ||= T.let(
            new(
              DEFAULT_WEIGHTS.merge(
                JSON.parse(File.read(File.join(DATA, "weights.json")), symbolize_names: true)
              )
            ),
            T.nilable(Hand)
          )
        end

        # The hand to grade a finished tab with. Trying each weight on pieces that teachers
        # and exam boards have graded showed that what counts is how far up the neck the hand
        # lives, and not how high a single note is.
        T::Sig::WithoutRuntime.sig { returns(Hand) }
        def grading = @grading ||= T.let(new(DEFAULT_WEIGHTS.merge(GRADING_WEIGHTS)), T.nilable(Hand))

        # The hand to compare fingerings with. Its weights never change.
        T::Sig::WithoutRuntime.sig { returns(Hand) }
        def yardstick = @yardstick ||= T.let(new(DEFAULT_WEIGHTS), T.nilable(Hand))

        # The same hand, for music that it may slur.
        T::Sig::WithoutRuntime.sig { returns(Hand) }
        def slurring = @slurring ||= T.let(new(DEFAULT_WEIGHTS, slurs: true), T.nilable(Hand))
      end

      T::Sig::WithoutRuntime.sig { returns(T::Hash[Symbol, Float]) }
      attr_reader :weights

      # With slurs a quick step on one string costs nothing more if a finger can make it without a pluck.
      T::Sig::WithoutRuntime.sig { params(weights: T::Hash[Symbol, Float], slurs: T::Boolean).void }
      def initialize(weights, slurs: false)
        @weights = weights
        @slurs = slurs
        @shapes = T.let({}, T::Hash[T::Array[T.untyped], T::Array[Shape]])
      end

      # --- holding a chord ---------------------------------------------------------

      # Fingers a chord, or returns nil if this hand can't hold it. usual leaves out the grips that need another finger than
      # the one for their fret: a player can choose one, but they are no choice for Mertz.
      T::Sig::WithoutRuntime.sig {
        params(places: T::Array[Place], max_span: Integer, usual: T::Boolean).returns(T.nilable(Shape))
      }
      def finger(places, max_span: MAX_SPAN, usual: false)
        stopped = places
          .select { |_, _, fret| fret.positive? }
          .map { |_, string, fret| [fret, string] }
          .sort
        opens = places.select { |_, _, fret| fret.zero? }.map { |_, string, _| string }
        return Shape.new(places:, cost: -weight(:open_bonus) * opens.size) if stopped.empty?

        span = millimeters(stopped.fetch(0).first, stopped.fetch(-1).first)
        return if span > max_span

        barre = barre_for(stopped, opens:)
        fingers = fingers_for(stopped, barre:, usual:) or return

        Shape.new(places:, fingers:, barre:, cost: price(places, fingers:, barre:, span:))
      end

      # Every way to play these pitches, best first.
      T::Sig::WithoutRuntime.sig do
        params(
          pitches: T::Array[Integer],
          tuning: T::Array[Integer],
          capo: Integer,
          max_span: Integer
        )
          .returns(
            T::Array[Shape]
          )
      end
      def shapes_for(pitches, tuning:, capo: 0, max_span: MAX_SPAN)
        @shapes[[pitches, tuning, capo, max_span]] ||= begin
          found = arrangements(pitches, tuning:, capo:).filter_map { |places|
            finger(places, max_span:, usual: true)
          }
          Common::Sorting.stable_sort_by(found, &:cost).first(MOST_SHAPES)
        end
      end

      # Shapes for a chord, thinning inner voices until something is playable.
      T::Sig::WithoutRuntime.sig do
        params(
          pitches: T::Array[Integer],
          tuning: T::Array[Integer],
          capo: Integer,
          max_span: Integer
        )
          .returns(
            Playable
          )
      end
      def playable(pitches, tuning:, capo:, max_span:)
        keep = pitches.uniq.sort
        dropped = T.let([], T::Array[Integer])
        until keep.empty?
          shapes = keep.size > STRINGS ? [] : shapes_for(keep, tuning:, capo:, max_span:)
          return Playable.new(pitches: keep, shapes:, dropped:) if shapes.any?

          victim = least_missed(keep)
          keep -= [victim]
          dropped << victim
        end

        Playable.new(pitches: [], shapes: [], dropped:)
      end

      # How awkward a chord is to hold, beyond its stretch. 0 is comfortable.
      T::Sig::WithoutRuntime.sig do
        params(
          places: T::Array[Place],
          fingers: T::Hash[Integer, Integer],
          barre: Integer
        )
          .returns(Integer)
      end
      def grip(places, fingers:, barre:)
        frets = places.map { |_, _, fret| fret }.select(&:positive?)
        return 0 if places.size < SMALLEST_CHORD || frets.empty?

        used = fingers.values.uniq.size
        awkward = 0
        awkward += ALL_FINGERS if used >= FINGERS
        awkward += ANY_BARRE if barre.positive?
        if used >= SMALLEST_CHORD && T.must(frets.max) - T.must(frets.min) >= WIDE_SPREAD
          awkward += SPREAD_FINGERS
        end

        awkward += MANY_STOPPED if frets.size >= MANY_NOTES
        awkward
      end

      # --- moving ------------------------------------------------------------------

      # Where the index finger ends up, and the cost of getting there. Open strings
      # need no hand, so they leave it where it was.
      #
      # The four frets of a position can sit anywhere that covers the shape. further
      # moves the hand some places beyond the nearest, for when the music is heading
      # that way.
      T::Sig::WithoutRuntime.sig do
        params(hand: T.nilable(Integer), shape: Shape, further: Integer)
          .returns([T.nilable(Integer), Float])
      end
      def move(hand, shape:, further: 0)
        low, high = shape.lowest, shape.highest
        return [hand, 0.0] unless low && high
        return [low, 0.0] unless hand
        return [hand, 0.0] if low >= hand && high < hand + POSITION
        return [hand, weight(:stretch)] if low >= hand && high == hand + POSITION

        # They all lie on one side of the hand, so the nearest is at one end.
        lowest = [low, [1, high - POSITION + 1].max].min
        landed = low < hand ? [low - further, lowest].max : [lowest + further, low].min
        [landed, weight(:leave_position) + weight(:per_fret_moved) * (landed - hand).abs]
      end

      # What it adds to a move that a whole chord has to land at the end of it. It grows
      # with the square of the speed: with time to spare it is nothing much, and in a
      # hurry it is what makes a piece brutal.
      T::Sig::WithoutRuntime.sig do
        params(from: Integer, to: Integer, shape: Shape, seconds: Float)
          .returns(Float)
      end
      def chord_jump(from:, to:, shape:, seconds:)
        frets = (to - from).abs - 1
        return 0.0 unless frets.positive?

        fingers = shape.fingers.values.uniq.size - 1
        return 0.0 unless fingers.positive?

        rush = UNHURRIED_JUMP / [seconds, FASTEST_JUMP].max
        weight(:chord_jump) * frets * fingers * rush ** 2
      end

      # The cost of going from one shape to another, and where the hand is afterwards.
      #
      #   gap       seconds since the last chord
      #   travel    seconds since the last fretted note: the hand can move while an
      #             open string sounds
      #   ringing   strings still holding a note
      T::Sig::WithoutRuntime.sig do
        params(
          from: T.nilable(Shape),
          hand: T.nilable(Integer),
          to: Shape,
          gap: Float,
          ringing: T::Array[Integer],
          travel: Float,
          further: Integer
        )
          .returns([Float, T.nilable(Integer)])
      end
      def transition(from:, hand:, to:, gap:, ringing: [], travel: gap, further: 0)
        landed, cost = move(hand, shape: to, further:)
        cost *= [hurry(travel), MOST_HURRIED_MOVE].min
        cost += chord_jump(from: hand, to: landed, shape: to, seconds: travel) if hand && landed
        if from
          cost += weight(:reach) * impossible_moves(from:, to:, gap:)
          cost += haste(from:, to:, frets: landed.to_i - hand.to_i, seconds: landed == hand ? gap : travel)
          cost += finger_hops(from:, to:) * hurry(gap) if landed == hand
        end

        cost += silenced(to, ringing:, frets: hand && landed ? landed - hand : 0) unless ringing.empty?
        [cost, landed]
      end

      private

      # What it costs to silence notes that should ring on, by taking their strings or by a far shift.
      T::Sig::WithoutRuntime.sig { params(shape: Shape, ringing: T::Array[Integer], frets: Integer).returns(Float) }
      def silenced(shape, ringing:, frets:)
        cost = weight(:cut) * shape.strings.count { |string| ringing.include?(string) }
        frets.abs > FAR_SHIFT ? cost + weight(:cut) * FAR_CUT_SHARE * ringing.size : cost
      end

      T::Sig::WithoutRuntime.sig { params(name: Symbol).returns(Float) }
      def weight(name) = @weights.fetch(name)

      T::Sig::WithoutRuntime.sig { params(low: Integer, high: Integer).returns(Float) }
      def millimeters(low, high) = FRET_MM.fetch(high) - FRET_MM.fetch(low)

      # Frets above a limit, or 0.
      T::Sig::WithoutRuntime.sig { params(fret: Integer, limit: Integer).returns(Integer) }
      def above(fret, limit) = [0, fret - limit].max

      # Every way to spread the pitches over the strings, one to a string.
      T::Sig::WithoutRuntime.sig do
        params(
          pitches: T::Array[Integer],
          tuning: T::Array[Integer],
          capo: Integer
        )
          .returns(T::Array[T::Array[Place]])
      end
      def arrangements(pitches, tuning:, capo:)
        pitches.reduce(T.let([[]], T::Array[T::Array[Place]])) do |found, pitch|
          places = tuning
            .each_with_index
            .map { |open, string| [pitch, string, pitch - open - capo] }
            .select { |_, _, fret| fret.between?(0, MAX_FRET - capo) }
          found.flat_map do |taken|
            used = taken.map { |_, string, _| string }
            places.reject { |_, string, _| used.include?(string) }.map { |place| taken + [place] }
          end
        end
      end

      # The melody and the bass go last, and a doubled note first.
      T::Sig::WithoutRuntime.sig { params(pitches: T::Array[Integer]).returns(Integer) }
      def least_missed(pitches)
        inner = pitches[1...-1] || []
        doubled = inner.find { |pitch|
          pitches.any? { |other|
            other != pitch &&
              (pitch - other) %
              OCTAVE == 0
          }
        }
        doubled || inner[inner.size / 2] || T.must(pitches.first)
      end

      # How many strings the first finger has to cover, or 0. It covers its lowest
      # string and everything above, so no open string may sit there.
      T::Sig::WithoutRuntime.sig do
        params(
          stopped: T::Array[[Integer, Integer]],
          opens: T::Array[Integer]
        )
          .returns(Integer)
      end
      def barre_for(stopped, opens:)
        low = T.must(stopped.first).first
        strings = stopped.select { |fret, _| fret == low }.map { |_, string| string }
        first, last = T.must(strings.min), T.must(strings.max)
        return 0 if strings.one? || opens.any? { |string| string > first }

        apart = stopped.size == FINGERS && last - first >= strings.size
        stopped.size > FINGERS || apart ? STRINGS - first : 0
      end

      # One finger to a fret where possible. Takes [fret, string] pairs in order and
      # returns a finger for each string, or nil when there aren't enough.
      T::Sig::WithoutRuntime.sig do
        params(stopped: T::Array[[Integer, Integer]], barre: Integer).returns(
          T.nilable(T::Hash[Integer, Integer])
        )
      end
      def assign_fingers(stopped, barre:)
        low = T.must(stopped.first).first
        barred, rest = stopped.partition { |fret, _| barre.positive? && fret == low }
        free = barre.positive? ? 2 : 1
        return if rest.size > FINGERS - free + 1

        following = free
        numbers = rest.map do |fret, _|
          finger = [following, [FINGERS, 1 + fret - low].min].max
          following = finger + 1
          finger
        end

        # Ran past the little finger, so use the last ones.
        numbers = (1..FINGERS).last(rest.size) if following > FINGERS + 1
        fingers = barred.to_h { |_, string| [string, 1] }
        rest.zip(numbers) { |(_, string), number| fingers[string] = T.must(number) }
        fingers
      end

      # One finger to a fret, or others where those can't reach.
      T::Sig::WithoutRuntime.sig do
        params(stopped: T::Array[[Integer, Integer]], barre: Integer, usual: T::Boolean).returns(
          T.nilable(T::Hash[Integer, Integer])
        )
      end
      def fingers_for(stopped, barre:, usual:)
        fingers = assign_fingers(stopped, barre:) or return
        return fingers if comfortable?(stopped, fingers:)

        other_fingers(stopped, barre:) unless usual
      end

      # With one finger to a fret, a wide grip can end up on fingers that are next to each other. B minor without its G,
      # x24x2, needs the little finger and not the ring finger.
      T::Sig::WithoutRuntime.sig do
        params(stopped: T::Array[[Integer, Integer]], barre: Integer).returns(
          T.nilable(T::Hash[Integer, Integer])
        )
      end
      def other_fingers(stopped, barre:)
        low = T.must(stopped.first).first
        barred, rest = stopped.partition { |fret, _| barre.positive? && fret == low }
        held = barred.to_h { |_, string| [string, 1] }
        ((barre.positive? ? 2 : 1)..FINGERS)
          .to_a
          .combination(rest.size)
          .lazy
          .map { |numbers|
            held.merge(rest.each_with_index.to_h { |(_, string), index| [string, numbers.fetch(index)] })
          }
          .find { |fingers| comfortable?(stopped, fingers:) }
      end

      # Fingers can't cross, and neighbors can only stretch so far.
      T::Sig::WithoutRuntime.sig do
        params(
          stopped: T::Array[[Integer, Integer]],
          fingers: T::Hash[Integer, Integer]
        )
          .returns(T::Boolean)
      end
      def comfortable?(stopped, fingers:)
        placed = stopped.map { |fret, string| [fingers.fetch(string), fret] }.sort
        Common::Neighbors.in(placed).all? do |(finger, fret), (next_finger, next_fret)|
          apart = next_finger - finger
          next_fret >= fret &&
            (apart.zero? ||
              millimeters(fret, next_fret) <= STRETCH_PER_FINGER *
              apart +
              STRETCH_SLACK)
        end
      end

      T::Sig::WithoutRuntime.sig do
        params(
          places: T::Array[Place],
          fingers: T::Hash[Integer, Integer],
          barre: Integer,
          span: Float
        )
          .returns(Float)
      end
      def price(places, fingers:, barre:, span:)
        stopped = places.select { |_, _, fret| fret.positive? }
        frets = stopped.map { |_, _, fret| fret }
        opens = places.size - stopped.size

        cost = weight(:finger) * fingers.values.uniq.size
        cost += weight(barre >= WHOLE_BARRE ? :barre : :half_barre) if barre.positive?
        cost += weight(:span) * [0, span - RELAXED_SPAN].max / SPAN_UNIT
        cost += height(stopped)
        cost += weight(:open_high) * opens if T.must(frets.min) > LOW_FRET
        cost -= weight(:open_bonus) * opens
        cost += weight(:grip) * grip(places, fingers:, barre:)
        # One is easy to mute.
        cost + weight(:muted_gap) * [0, skipped_strings(places) - 1].max
      end

      # What it costs to be up the neck.
      T::Sig::WithoutRuntime.sig { params(stopped: T::Array[Place]).returns(Float) }
      def height(stopped)
        frets = stopped.map { |_, _, fret| fret }
        low, high = T.must(frets.min), T.must(frets.max)
        bass = stopped.select { |_, string, _| string < BASS_STRINGS }
        cost = weight(:high_fret) * above(high, HIGH_FRET)
        cost += weight(:body) * above(high, NECK_JOINT)
        cost += weight(:position) * frets.sum { |fret| above(fret, LOW_POSITION) }
        cost += weight(:above_14) * frets.sum { |fret| above(fret, LAST_EASY_FRET) }
        cost += weight(:high_bass) * bass.sum { |_, _, fret| above(fret, LOW_FRET) }
        cost + weight(:hand_height) * (low - 1)
      end

      # Strings inside a chord that don't sound.
      T::Sig::WithoutRuntime.sig { params(places: T::Array[Place]).returns(Integer) }
      def skipped_strings(places)
        strings = places.map { |_, string, _| string }
        T.must(strings.max) - T.must(strings.min) + 1 - strings.size
      end

      # How much harder a move gets with little time for it.
      T::Sig::WithoutRuntime.sig { params(seconds: Float).returns(Float) }
      def hurry(seconds) = 1 + [MOST_HURRY, MOVE_TIME / [seconds, SHORTEST_TIME].max].min

      # What it costs to have too little time.
      T::Sig::WithoutRuntime.sig { params(from: Shape, to: Shape, frets: Integer, seconds: Float).returns(Float) }
      def haste(from:, to:, frets:, seconds:)
        return 0.0 unless Haste.too_fast?(from:, to:, frets: frets.abs, seconds:)

        @slurs && Slurs.joins?(from:, to:, seconds:) ? 0.0 : weight(:haste)
      end

      # How many ways a move is out of reach: too wide for one hand, or too far to jump.
      T::Sig::WithoutRuntime.sig { params(from: Shape, to: Shape, gap: Float).returns(Integer) }
      def impossible_moves(from:, to:, gap:)
        low, high, next_low, next_high = from.lowest, from.highest, to.lowest, to.highest
        return 0 unless low && high && next_low && next_high

        count = 0
        if gap <= STRETCH_TIME && millimeters([low, next_low].min, [high, next_high].max) > MAX_SPAN
          count += 1
        end

        jump = [next_low - high, low - next_high].max
        count += 1 if gap <= JUMP_TIME && jump > (gap <= QUICK_JUMP_TIME ? QUICK_JUMP : JUMP)
        count
      end

      # What it costs fingers to change strings while the hand stays put.
      T::Sig::WithoutRuntime.sig { params(from: Shape, to: Shape).returns(Float) }
      def finger_hops(from:, to:)
        before = from.fingers.invert
        crossed = to.fingers.sum { |string, finger| (before.fetch(finger, string) - string).abs }
        weight(:hop) * HOP_SHARE * crossed
      end
    end
  end
end
