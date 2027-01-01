# typed: strict
# frozen_string_literal: true

module Mertz
  module Guitar
    # One moment of a finished fingering: what is held, until when each pitch rings,
    # and what it cost to get there.
    class Step
      extend T::Sig

      T::Sig::WithoutRuntime.sig { returns(Integer) }
      attr_reader :tick

      T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, Integer]) }
      attr_reader :ends

      T::Sig::WithoutRuntime.sig { returns(Hand::Shape) }
      attr_reader :shape

      T::Sig::WithoutRuntime.sig { returns(Float) }
      attr_reader :cost

      T::Sig::WithoutRuntime.sig {
        params(tick: Integer, ends: T::Hash[Integer, Integer], shape: Hand::Shape, cost: Float).void
      }
      def initialize(tick:, ends:, shape:, cost:)
        @tick = tick
        @ends = ends
        @shape = shape
        @cost = cost
      end

      # A copy whose notes can end elsewhere. Another version may begin with the same step.
      T::Sig::WithoutRuntime.sig { returns(Step) }
      def apart = Step.new(tick:, ends: ends.dup, shape:, cost:)

      # Stops writing a note as ringing once the hand has to leave it: its string is
      # needed again, or the next shape is out of reach of its fret.
      T::Sig::WithoutRuntime.sig { params(steps: T::Array[Step]).void }
      def self.release(steps)
        steps.each_with_index do |step, index|
          step.shape.places.each do |pitch, string, fret|
            later = steps.drop(index + 1).take_while { |following|
              following.tick < step.ends.fetch(pitch)
            }
            leaving = later.find { |following|
              following.shape.strings.include?(string) ||
                out_of_reach?(fret, shape: following.shape)
            }
            step.ends[pitch] = leaving.tick if leaving
          end
        end
      end

      T::Sig::WithoutRuntime.sig { params(fret: Integer, shape: Hand::Shape).returns(T::Boolean) }
      def self.out_of_reach?(fret, shape:)
        low, high = shape.lowest, shape.highest
        return false unless fret.positive? && low && high

        T.must(
          Hand::FRET_MM[[high, fret].max]
        ) -
          T.must(Hand::FRET_MM[[low, fret].min]) > Hand::MAX_SPAN
      end

      private_class_method :out_of_reach?
    end

    # What the solver has to respect.
    class Constraints < T::Struct
      extend T::Sig

      # Keep every note of a measure in its own octave, instead of pinning a position.
      WRITTEN = :written

      # Notes that keep their octave.
      const :held, T::Set[Strike], factory: -> { Set.new }

      # Notes that may be left out, at a price.
      const :soft, T::Hash[Strike, Integer], default: {}

      # Note => the voice that it belongs to. A voice that sings should sing on, and one that is silent should stay so
      # for a while.
      const :voices, T::Hash[Strike, Integer], default: {}

      # The melody, whose string should keep ringing.
      const :tune, T::Set[Strike], factory: -> { Set.new }

      # Tick => [[string, fret], ...], how a figure is played elsewhere.
      const :usual, T::Hash[Integer, T::Array[[Integer, Integer]]], default: {}

      # Tick => [[string, fret], ...], chosen by hand.
      const :exact, T::Hash[Integer, T::Array[[Integer, Integer]]], default: {}

      # Tick => what a new grip costs there, where the hand has too many of them.
      const :calm, T::Hash[Integer, Float], default: {}

      # Notes that somebody slurred from the one before, which has to be on the same string for that.
      const :slurs, T::Set[Strike], factory: -> { Set.new }

      # Measure number => hand position, or WRITTEN.
      const :pins, T::Hash[Integer, T.any(Integer, Symbol)], default: {}

      # The measures that the pins refer to.
      const :measures, T::Array[Songs::Measure], default: []

      # All that they say about a moment with these notes.
      T::Sig::WithoutRuntime.sig { params(tick: Integer, pitches: T::Array[Integer]).returns(T::Array[T.untyped]) }
      def at(tick, pitches)
        notes = pitches.map { |pitch|
          strike = [tick, pitch]
          [held.include?(strike), tune.include?(strike), soft[strike], voices[strike]]
        }
        [notes, calm[tick], calm.empty?, usual[tick], exact[tick], pin_at(tick)]
      end

      T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(T.nilable(T.any(Integer, Symbol))) }
      def pin_at(tick)
        return if pins.empty?

        measure = measures.find { |candidate| candidate.include?(tick) }
        pins[measure.number] if measure
      end
    end

    # Every chord gets all the ways it can be fretted. A beam search then finds the
    # cheapest path through the piece, so each position is chosen with what follows
    # in mind.
    class Solver
      extend T::Sig

      # What it costs to play a figure in another way than elsewhere. A shift costs more.
      UNFAMILIAR = 1.5

      # How many paths to keep at each moment.
      BEAM = 60

      # How many shapes to try when a note changes octave.
      VARIANT_SHAPES = 8

      # How many shapes to try when a note is left out.
      THINNED_SHAPES = 12

      # How many places to try beyond the nearest hand position.
      FURTHEST = 3

      # What it costs that a voice falls silent or comes back.
      STUTTER = 15.0

      # What it costs to break a slur, about as much as a move that comes too soon.
      BROKEN_SLUR = 12.0

      # Seconds since the last note, at the start of a piece.
      LONG_AGO = 10.0

      # What losing every note would add to the score.
      DROPPED = 8.0

      # What moving every note by octaves would add.
      MOVED = 4.0

      # The outcome. Lower scores are better.
      class Result < T::Struct
        extend T::Sig

        const :tuning, String
        const :capo, Integer
        const :transpose, Integer
        const :steps, T::Array[Step]
        const :dropped, T::Array[Strike]

        # Notes shifted by octaves to fit the instrument.
        const :moved, Integer

        # Tick => notes shifted to stay in position.
        const :octaved, T::Hash[Integer, Integer]
        const :score, Float

        # The same music, fingered in another way.
        T::Sig::WithoutRuntime.sig { params(steps: T::Array[Step]).returns(Result) }
        def fingered(steps)
          Result.new(tuning:, capo:, transpose:, steps:, dropped:, moved:, octaved:, score:)
        end
      end

      # One way to play a moment. octaved counts notes put in another octave.
      class Option
        extend T::Sig

        T::Sig::WithoutRuntime.sig { returns(Hand::Shape) }
        attr_reader :shape

        T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, Integer]) }
        attr_reader :ends

        T::Sig::WithoutRuntime.sig { returns(Integer) }
        attr_reader :octaved

        T::Sig::WithoutRuntime.sig { returns(Float) }
        attr_reader :price

        T::Sig::WithoutRuntime.sig {
          params(shape: Hand::Shape, ends: T::Hash[Integer, Integer], octaved: Integer, price: Float).void
        }
        def initialize(shape:, ends:, octaved: 0, price: 0.0)
          @shape = shape
          @ends = ends
          @octaved = octaved
          @price = price
        end

        # What it costs wherever the hand comes from.
        T::Sig::WithoutRuntime.sig { returns(Float) }
        def own_cost = shape.cost + price
      end

      # A path through the piece so far, linked back to where it came from.
      class Path
        extend T::Sig

        T::Sig::WithoutRuntime.sig { returns(Float) }
        attr_accessor :total

        T::Sig::WithoutRuntime.sig { returns(T.nilable(Step)) }
        attr_reader :step

        T::Sig::WithoutRuntime.sig { returns(Integer) }
        attr_reader :octaved

        T::Sig::WithoutRuntime.sig { returns(T.nilable(Integer)) }
        attr_reader :hand

        # String => when it stops.
        T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, Integer]) }
        attr_reader :ringing

        # When the hand last had to be somewhere.
        T::Sig::WithoutRuntime.sig { returns(T.nilable(Integer)) }
        attr_reader :fretted_at

        T::Sig::WithoutRuntime.sig { returns(T.nilable(Integer)) }
        attr_reader :tune_string

        T::Sig::WithoutRuntime.sig { returns(Integer) }
        attr_reader :tune_until

        T::Sig::WithoutRuntime.sig { returns(T.nilable(Path)) }
        attr_reader :previous

        # What the fingers are on, if anybody asks for that.
        T::Sig::WithoutRuntime.sig { returns(Grips::Held) }
        attr_reader :held

        # Voice => whether its last note was played.
        T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, T::Boolean]) }
        attr_accessor :singing

        T::Sig::WithoutRuntime.sig {
          params(
            total: Float,
            step: T.nilable(Step),
            octaved: Integer,
            hand: T.nilable(Integer),
            ringing: T::Hash[Integer, Integer],
            fretted_at: T.nilable(Integer),
            tune_string: T.nilable(Integer),
            tune_until: Integer,
            previous: T.nilable(Path),
            held: Grips::Held,
            singing: T::Hash[Integer, T::Boolean]
          )
            .void
        }
        def initialize(
          total:,
          step: nil,
          octaved: 0,
          hand: nil,
          ringing: {},
          fretted_at: nil,
          tune_string: nil,
          tune_until: 0,
          previous: nil,
          held: {},
          singing: {}
        )
          @total = total
          @step = step
          @octaved = octaved
          @hand = hand
          @ringing = ringing
          @fretted_at = fretted_at
          @tune_string = tune_string
          @tune_until = tune_until
          @previous = previous
          @held = held
          @singing = singing
        end

        # Every path that led to this one, from the start of the piece, and this one.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Path]) }
        def whole
          paths = T.let([], T::Array[Path])
          path = T.let(self, T.nilable(Path))
          while path&.step
            paths.unshift(path)
            path = path.previous
          end

          paths
        end

        # What it costs that voices start or stop. Each is whether its note is played now.
        T::Sig::WithoutRuntime.sig { params(voices: T::Hash[Integer, T::Boolean]).returns(Float) }
        def stutter(voices) = STUTTER * voices.count { |voice, sung| singing.fetch(voice, sung) != sung }

        # String => when it stops, once a step is struck.
        T::Sig::WithoutRuntime.sig { params(step: Step).returns(T::Hash[Integer, Integer]) }
        def ringing_after(step)
          struck = step.shape.places.to_h { |pitch, string, _| [string, step.ends.fetch(pitch)] }
          ringing.select { |_, stop| stop > step.tick }.merge(struck)
        end

        # What the fingers are on then, with the hand in this position.
        T::Sig::WithoutRuntime.sig { params(step: Step, hand: T.nilable(Integer), now: Float).returns(Grips::Held) }
        def held_after(step, hand:, now:)
          shape = step.shape
          moved = !self.hand.nil? && self.hand() != hand
          Grips.after(held, shape:, now:, anew: Grips.new?(held, shape:, now:, moved:))
        end
      end

      # What a path looks like from the next moment.
      class Approach
        extend T::Sig

        T::Sig::WithoutRuntime.sig { returns(Path) }
        attr_reader :path

        T::Sig::WithoutRuntime.sig { returns(T.nilable(Hand::Shape)) }
        attr_reader :shape

        T::Sig::WithoutRuntime.sig { returns(Float) }
        attr_reader :gap

        T::Sig::WithoutRuntime.sig { returns(Float) }
        attr_reader :travel

        T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
        attr_reader :ringing

        # The tune's string, if using it now would cut the tune short.
        T::Sig::WithoutRuntime.sig { returns(T.nilable(Integer)) }
        attr_reader :tune_string

        T::Sig::WithoutRuntime.sig {
          params(
            path: Path,
            gap: Float,
            travel: Float,
            ringing: T::Array[Integer],
            shape: T.nilable(Hand::Shape),
            tune_string: T.nilable(Integer)
          )
            .void
        }
        def initialize(path:, gap:, travel:, ringing:, shape: nil, tune_string: nil)
          @path = path
          @shape = shape
          @gap = gap
          @travel = travel
          @ringing = ringing
          @tune_string = tune_string
        end
      end

      # Where the hand could end up, and what getting there costs.
      Landings = T.type_alias { T::Array[[T.nilable(Integer), Float]] }

      # octaves allows notes to change octave when that keeps the hand in place. beginnings is for whoever fingers
      # versions of the same piece with the same hand, tuning and tempo.
      T::Sig::WithoutRuntime.sig do
        params(
          clock: Songs::Clock,
          tuning: String,
          capo: Integer,
          transpose: Integer,
          max_span: Integer,
          beam: Integer,
          constraints: Constraints,
          hand: Hand,
          octaves: T::Boolean,
          beginnings: Beginnings
        )
          .void
      end
      def initialize(
        clock:,
        tuning:,
        capo: 0,
        transpose: 0,
        max_span: Hand::MAX_SPAN,
        beam: BEAM,
        constraints: Constraints.new,
        hand: Hand.fitted,
        octaves: true,
        beginnings: Beginnings.new
      )
        @clock = clock
        @tuning_name = tuning
        @tuning = T.let(Fretboard.parse_tuning(tuning), T::Array[Integer])
        @capo = capo
        @transpose = transpose
        @max_span = max_span
        @beam = beam
        @constraints = constraints
        @hand = hand
        @octaves = octaves
        @beginnings = beginnings
        @anew = T.let({}, T::Hash[T::Array[T.untyped], T::Boolean])
        @lowest = T.let(T.must(@tuning.first) + capo, Integer)
        @highest = T.let(T.must(@tuning.last) + Hand::MAX_FRET, Integer)
      end

      T::Sig::WithoutRuntime.sig { params(notes: T::Array[Span]).returns(Result) }
      def solve(notes)
        fitted = notes.map { |start, stop, pitch| [start, stop, fit_range(pitch + @transpose)] }
        moved = notes.count { |_, _, pitch| outside?(pitch + @transpose) }
        parts = chords_in(fitted)
          .map { |tick, chord| [tick, chord, @constraints.at(tick, chord.keys)] }
          .each_slice(Beginnings::PART)
          .to_a
        paths, dropped = @beginnings.through(parts, [[Path.new(total: 0.0)], []]) { |part, state|
          part.reduce(state) { |(before, gone), (tick, chord)| onward(before, tick:, chord:, dropped: gone) }
        }
        finish(T.must(paths.min_by(&:total)), dropped:, moved:, count: notes.size)
      end

      private

      # The ways to play it up to and with a moment, and all that no hand could play by then.
      T::Sig::WithoutRuntime.sig do
        params(
          paths: T::Array[Path],
          tick: Integer,
          chord: T::Hash[Integer, Integer],
          dropped: T::Array[Strike]
        )
          .returns(Beginnings::State)
      end
      def onward(paths, tick:, chord:, dropped:)
        chord, shapes, gone = playable_at(tick, chord:)
        options = options_for(tick, chord:, shapes:)
        paths = advance(paths, tick:, chord:, options:) if chord.any?
        [paths, dropped + gone.map { |pitch| [tick, pitch] }]
      end

      # What a hand can play of a chord, in which shapes, and what it had to leave out. There are no shapes yet for one that
      # may be thinned.
      T::Sig::WithoutRuntime.sig do
        params(tick: Integer, chord: T::Hash[Integer, Integer])
          .returns([T::Hash[Integer, Integer], T::Array[Hand::Shape], T::Array[Integer]])
      end
      def playable_at(tick, chord:)
        playable = @hand.playable(chord.keys, tuning: @tuning, capo: @capo, max_span: @max_span)
        return [chord, playable.shapes, []] if @constraints.exact.key?(tick)
        return [chord, [], []] if thins?(tick, chord:, playable:)

        [playable.pitches.to_h { |pitch| [pitch, chord.fetch(pitch)] }, playable.shapes, playable.dropped]
      end

      # Whether no hand can play all of it, and it can do without some that may go. Their prices say which, so that a note
      # that has to stay never goes for one of those.
      T::Sig::WithoutRuntime.sig {
        params(tick: Integer, chord: T::Hash[Integer, Integer], playable: Hand::Playable).returns(T::Boolean)
      }
      def thins?(tick, chord:, playable:)
        playable.dropped.any? && thinned(tick, chord:, spare: spare_notes(tick, chord:)).any?
      end

      # Moves a note outside the instrument by whole octaves.
      T::Sig::WithoutRuntime.sig { params(pitch: Integer).returns(Integer) }
      def fit_range(pitch)
        pitch += OCTAVE while pitch < @lowest
        pitch -= OCTAVE while pitch > @highest
        pitch
      end

      T::Sig::WithoutRuntime.sig { params(pitch: Integer).returns(T::Boolean) }
      def outside?(pitch) = !pitch.between?(@lowest, @highest)

      # Tick => pitch => when it stops, in order of time.
      T::Sig::WithoutRuntime.sig { params(notes: T::Array[Span]).returns(T::Hash[Integer, T::Hash[Integer, Integer]]) }
      def chords_in(notes)
        notes.group_by(&:first).sort.to_h do |tick, struck|
          stops = T.let({}, T::Hash[Integer, Integer])
          struck.each { |_, stop, pitch| stops[pitch] = [stop, stops.fetch(pitch, 0)].max }
          [tick, stops.sort.to_h]
        end
      end

      # --- ways to play one moment -------------------------------------------------

      T::Sig::WithoutRuntime.sig do
        params(
          tick: Integer,
          chord: T::Hash[Integer, Integer],
          shapes: T::Array[Hand::Shape]
        )
          .returns(T::Array[Option])
      end
      def options_for(tick, chord:, shapes:)
        pin = @constraints.pin_at(tick)
        fixed = chord.keys.select { |pitch| @constraints.held.include?([tick, pitch]) }
        spare = spare_notes(tick, chord:)

        options = shapes.map { |shape| Option.new(shape:, ends: chord) } + in_other_octaves(chord)
        options = prefer(options) { |option| fixed.all? { |pitch| option.ends.key?(pitch) } }
        options = pinned(options, pin:)
        options += thinned(tick, chord:, spare:)

        needed = fixed - spare
        options = prefer(options) { |option|
          needed.all? { |pitch| option.ends.key?(pitch) } && (option.octaved.zero? || spare.empty?)
        }
        options = pinned(options, pin:) unless pin == Constraints::WRITTEN
        options = familiar(options, tick:)
        exact = @constraints.exact[tick]
        exact ? chosen_by_hand(options, places: exact, chord:) : options
      end

      T::Sig::WithoutRuntime.sig { params(option: Option).returns(Option) }
      def dearer(option)
        shape, ends, octaved = option.shape, option.ends, option.octaved
        Option.new(shape:, ends:, octaved:, price: option.price + UNFAMILIAR)
      end

      # The options, at a small price for playing a figure in another way than elsewhere.
      T::Sig::WithoutRuntime.sig { params(options: T::Array[Option], tick: Integer).returns(T::Array[Option]) }
      def familiar(options, tick:)
        usual = @constraints.usual[tick] or return options
        options.map do |option|
          places = option.shape.places.map { |_, string, fret| [string, fret] }.sort
          places == usual ? option : dearer(option)
        end
      end

      T::Sig::WithoutRuntime.sig { params(tick: Integer, chord: T::Hash[Integer, Integer]).returns(T::Array[Integer]) }
      def spare_notes(tick, chord:)
        chord.keys.select { |pitch| @constraints.soft.key?([tick, pitch]) }
      end

      # The options that pass a test, or all of them if none does.
      T::Sig::WithoutRuntime.sig do
        params(
          options: T::Array[Option],
          test: T.proc.params(option: Option).returns(T.untyped)
        )
          .returns(
            T::Array[Option]
          )
      end
      def prefer(options, &test)
        passing = options.select(&test)
        passing.empty? ? options : passing
      end

      T::Sig::WithoutRuntime.sig do
        params(
          options: T::Array[Option],
          pin: T.nilable(T.any(Integer, Symbol))
        )
          .returns(T::Array[Option])
      end
      def pinned(options, pin:)
        case pin
        when Integer
          prefer(options) { |option| option.shape.within?(pin) }
        when Constraints::WRITTEN
          prefer(options) { |option| option.octaved.zero? }
        else
          options
        end
      end

      # The chord with its top, its bottom or every note an octave away.
      T::Sig::WithoutRuntime.sig { params(chord: T::Hash[Integer, Integer]).returns(T::Array[Option]) }
      def in_other_octaves(chord)
        return [] unless @octaves

        pitches = chord.keys.sort
        top, bottom = T.must(pitches.last), T.must(pitches.first)
        shifts = [{top => -OCTAVE}, {bottom => OCTAVE}, {bottom => -OCTAVE}]
        shifts << pitches.to_h { |pitch| [pitch, -OCTAVE] } if pitches.size > 1
        shifts.flat_map do |shift|
          ends = shifted(chord, shift:) or next []

          price = shift.values.sum(0.0) { |by|
            @hand.weights.fetch(by.negative? ? :octave_down : :octave)
          }
          shapes(ends).first(VARIANT_SHAPES).map { |shape|
            Option.new(shape:, ends:, octaved: shift.size, price:)
          }
        end
      end

      # A chord with some notes moved, or nil if one leaves the instrument or lands
      # on another note.
      T::Sig::WithoutRuntime.sig do
        params(chord: T::Hash[Integer, Integer], shift: T::Hash[Integer, Integer]).returns(
          T.nilable(T::Hash[Integer, Integer])
        )
      end
      def shifted(chord, shift:)
        ends = chord.dup
        shift.each do |pitch, by|
          target = pitch + by
          return nil if !target.between?(@lowest, @highest) || ends.key?(target)

          ends[target] = T.must(ends.delete(pitch))
        end

        ends
      end

      # The chord without some of the notes that may go.
      T::Sig::WithoutRuntime.sig do
        params(
          tick: Integer,
          chord: T::Hash[Integer, Integer],
          spare: T::Array[Integer]
        )
          .returns(T::Array[Option])
      end
      def thinned(tick, chord:, spare:)
        (1..spare.size).flat_map { |count| spare.combination(count).to_a }.flat_map do |gone|
          ends = chord.reject { |pitch, _| gone.include?(pitch) }
          next [] if ends.empty?

          price = gone.sum { |pitch| @constraints.soft.fetch([tick, pitch]) }.to_f
          shapes(ends).first(THINNED_SHAPES).map { |shape| Option.new(shape:, ends:, price:) }
        end
      end

      T::Sig::WithoutRuntime.sig { params(ends: T::Hash[Integer, Integer]).returns(T::Array[Hand::Shape]) }
      def shapes(ends)
        @hand.shapes_for(ends.keys.sort, tuning: @tuning, capo: @capo, max_span: @max_span)
      end

      # The options with exactly these places, or that shape whatever it costs.
      T::Sig::WithoutRuntime.sig do
        params(
          options: T::Array[Option],
          places: T::Array[[Integer, Integer]],
          chord: T::Hash[Integer, Integer]
        )
          .returns(T::Array[Option])
      end
      def chosen_by_hand(options, places:, chord:)
        same = options.select { |option|
          option.shape.places.map { |_, string, fret| [string, fret] }.sort == places.sort
        }
        return same if same.any?

        written = places.sort.map { |string, fret|
          [T.must(@tuning[string]) + @capo + fret, string, fret]
        }
        fingers = @hand.finger(written, max_span: 2 * Hand::MAX_SPAN)&.fingers || {}
        [Option.new(shape: Hand::Shape.new(places: written, fingers:, cost: 0.0), ends: chord.dup)]
      end

      # --- the search --------------------------------------------------------------

      T::Sig::WithoutRuntime.sig do
        params(
          paths: T::Array[Path],
          tick: Integer,
          chord: T::Hash[Integer, Integer],
          options: T::Array[Option]
        )
          .returns(T::Array[Path])
      end
      def advance(paths, tick:, chord:, options:)
        approaches = paths.map { |path| approach(path, tick:, chord:) }
        following = Common::Sorting
          .stable_sort_by(arrivals(options, approaches:, tick:), &:total)
          .first(@beam)
          .map { |path| with_ringing(path, tick:) }

        spare = spare_notes(tick, chord:)
        return following unless spare.size == chord.size && T.must(paths.first).step

        skipping = paths.map { |path| without(path, tick:, spare:) }

        Common::Sorting.stable_sort_by(following + skipping, &:total).first(@beam)
      end

      # The path that leaves a whole moment out.
      T::Sig::WithoutRuntime.sig { params(path: Path, tick: Integer, spare: T::Array[Integer]).returns(Path) }
      def without(path, tick:, spare:)
        silent = voices_at(tick, ends: {})
        copy = path.dup
        copy.total += spare.sum { |pitch| @constraints.soft.fetch([tick, pitch]) } + path.stutter(silent)
        copy.singing = path.singing.merge(silent)
        copy
      end

      T::Sig::WithoutRuntime.sig {
        params(path: Path, tick: Integer, chord: T::Hash[Integer, Integer]).returns(Approach)
      }
      def approach(path, tick:, chord:)
        now = @clock.seconds_at(tick)
        step, fretted_at = path.step, path.fretted_at
        new_tune = chord.keys.any? { |pitch| @constraints.tune.include?([tick, pitch]) }
        Approach.new(
          path:,
          shape: step&.shape,
          gap: step ? now - @clock.seconds_at(step.tick) : LONG_AGO,
          travel: fretted_at ? now - @clock.seconds_at(fretted_at) : LONG_AGO,
          ringing: path.ringing.select { |_, stop| stop > tick }.keys,
          tune_string: (path.tune_string if path.tune_until > tick && !new_tune)
        )
      end

      # The ways into all the options that can be among the cheapest. No move costs less than nothing, and the paths
      # come in order of their cost. So after the first that is too dear by itself, the others needn't be tried.
      T::Sig::WithoutRuntime.sig {
        params(options: T::Array[Option], approaches: T::Array[Approach], tick: Integer).returns(T::Array[Path])
      }
      def arrivals(options, approaches:, tick:)
        cheapest = T.let([], T::Array[Float])
        options.flat_map do |option|
          most = cheapest.fetch(@beam - 1, Float::INFINITY)
          near = approaches.take_while { |approach| approach.path.total + option.own_cost <= most }
          found = arrivals_at(option, approaches: near, tick:)
          cheapest = [*cheapest, *found.map(&:total)].min(@beam)
          found
        end
      end

      # The cheapest way into an option for each place the hand could end up.
      T::Sig::WithoutRuntime.sig do
        params(
          option: Option,
          approaches: T::Array[Approach],
          tick: Integer
        )
          .returns(T::Array[Path])
      end
      def arrivals_at(option, approaches:, tick:)
        own_cost = option.own_cost
        voices = voices_at(tick, ends: option.ends)
        best = {}
        approaches.each do |approach|
          broken = approach.path.stutter(voices)
          landings(option.shape, approach:, tick:).each do |hand, cost|
            total = approach.path.total + own_cost + cost + broken
            known = best[hand]
            best[hand] = [total, own_cost + cost + broken, approach] if known.nil? || total < known.first
          end
        end

        best.map do |hand, (total, cost, approach)|
          step = Step.new(tick:, ends: option.ends, shape: option.shape, cost:)
          Path.new(total:, step:, octaved: option.octaved, hand:, previous: approach.path)
        end
      end

      # Voice => whether its note at a moment is one of these.
      T::Sig::WithoutRuntime.sig {
        params(tick: Integer, ends: T::Hash[Integer, Integer]).returns(T::Hash[Integer, T::Boolean])
      }
      def voices_at(tick, ends:)
        @struck ||= T.let(
          @constraints.voices.group_by { |(start, _), _| start },
          T.nilable(T::Hash[Integer, T::Array[[Strike, Integer]]])
        )
        (@struck[tick] || []).to_h { |(_, pitch), voice| [voice, ends.key?(pitch)] }
      end

      # Where the hand could end up, and what getting there costs.
      T::Sig::WithoutRuntime.sig do
        params(shape: Hand::Shape, approach: Approach, tick: Integer)
          .returns(Landings)
      end
      def landings(shape, approach:, tick:)
        before = approach.path.hand
        cuts_tune = shape.strings.include?(approach.tune_string)
        silenced = cuts_tune ? @hand.weights.fetch(:silence_tune) : 0.0
        silenced += BROKEN_SLUR if Slurs.broken?(approach.shape, shape, tick:, slurs: @constraints.slurs)
        price = @constraints.calm[tick]
        found = []
        (0..FURTHEST).each do |further|
          cost, hand = enter(shape, approach:, further:)
          if price && new_grip?(shape, approach:, now: @clock.seconds_at(tick), moved: !before.nil? && hand != before)
            cost += price
          end

          found << [hand, cost + silenced]
          # The hand did not move.
          break if hand == before || shape.hand.nil?
        end

        found
      end

      # Whether the hand has to give up its grip in a hurry, for a chord.
      T::Sig::WithoutRuntime.sig {
        params(shape: Hand::Shape, approach: Approach, now: Float, moved: T::Boolean)
          .returns(T::Boolean)
      }
      def new_grip?(shape, approach:, now:, moved:)
        return false if shape.frets.size < 2 || approach.gap >= Grips::QUICK

        key = [approach.path.held.reject { |_, at| now - at > Grips::HOLD }.keys, shape.places, moved]
        @anew.fetch(key) { @anew[key] = Grips.new?(approach.path.held, shape:, now:, moved:) }
      end

      T::Sig::WithoutRuntime.sig do
        params(shape: Hand::Shape, approach: Approach, further: Integer)
          .returns([Float, T.nilable(Integer)])
      end
      def enter(shape, approach:, further:)
        @hand.transition(
          from: approach.shape,
          hand: approach.path.hand,
          to: shape,
          gap: approach.gap,
          ringing: approach.ringing,
          travel: approach.travel,
          further:
        )
      end

      # Fills in what a path that made the cut leaves sounding.
      T::Sig::WithoutRuntime.sig { params(path: Path, tick: Integer).returns(Path) }
      def with_ringing(path, tick:)
        previous, step = T.must(path.previous), T.must(path.step)
        sung = step.shape.places.find { |pitch, _, _| @constraints.tune.include?([tick, pitch]) }
        Path.new(
          total: path.total,
          step:,
          octaved: path.octaved,
          hand: path.hand,
          previous:,
          ringing: previous.ringing_after(step),
          fretted_at: step.shape.hand ? tick : previous.fretted_at,
          held: @constraints.calm.empty? ? {} : previous.held_after(step, hand: path.hand, now: @clock.seconds_at(tick)),
          tune_string: sung&.fetch(1) || previous.tune_string,
          tune_until: sung ? step.ends.fetch(sung[0]) : previous.tune_until,
          singing: previous.singing.merge(voices_at(tick, ends: step.ends))
        )
      end

      # --- the outcome -------------------------------------------------------------

      T::Sig::WithoutRuntime.sig do
        params(
          last: Path,
          dropped: T::Array[Strike],
          moved: Integer,
          count: Integer
        )
          .returns(Result)
      end
      def finish(last, dropped:, moved:, count:)
        paths = last.whole
        steps = paths.map { |path| T.must(path.step).apart }
        octaved = paths.to_h { |path| [T.must(path.step).tick, path.octaved] }
        Step.release(steps)
        Result.new(
          tuning: @tuning_name,
          capo: @capo,
          transpose: @transpose,
          steps:,
          dropped:,
          moved:,
          octaved: octaved.select { |_, notes| notes.positive? },
          score: score_of(steps, dropped: dropped.size.fdiv(count), moved: moved.fdiv(count))
        )
      end

      # dropped and moved are shares of all the notes.
      T::Sig::WithoutRuntime.sig { params(steps: T::Array[Step], dropped: Float, moved: Float).returns(Float) }
      def score_of(steps, dropped:, moved:)
        steps.sum(&:cost) / [1, steps.size].max + DROPPED * dropped + MOVED * moved
      end
    end
  end
end
