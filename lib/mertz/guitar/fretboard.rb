# typed: strict
# frozen_string_literal: true

require "json"

module Mertz
  module Guitar
    # A note on the neck: its MIDI number, its string and its fret. String 0 is the
    # sixth (lowest) string.
    Place = T.type_alias { [Integer, Integer, Integer] }

    # One way to hold a set of notes. position is where the index finger sits.
    class Shape < T::Struct
      extend T::Sig

      const :places, T::Array[Place]
      const :position, T.nilable(Integer)
      const :cost, Float
      const :reach, Float
      const :barre, T::Boolean

      # How a chord shape writes a string that isn't played.
      MUTED = "x"

      T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
      def midis = places.map(&:first).sort

      T::Sig::WithoutRuntime.sig { returns(Integer) }
      def open_strings = places.count { |_, _, fret| fret.zero? }

      # Sixth string first: x32010, or x-10-12-12-12-10 above the ninth fret.
      T::Sig::WithoutRuntime.sig { returns(String) }
      def to_s
        frets = Array.new(STRINGS, MUTED)
        places.each { |_, string, fret| frets[string] = fret.to_s }
        frets.join(frets.any? { |fret| fret.size > 1 } ? "-" : "")
      end
    end

    # A shape chosen for a chord. missing lists the tones it leaves out.
    class Voicing < T::Struct
      extend T::Sig

      const :chord, Theory::Chord
      const :shape, Shape
      const :missing, T::Array[Symbol]
      const :cost, Float

      T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
      def midis = shape.midis

      T::Sig::WithoutRuntime.sig { returns(T::Array[Theory::Pitch]) }
      def pitches = midis.map { |midi| chord.spell(midi) }

      T::Sig::WithoutRuntime.sig { returns(String) }
      def to_s = "#{chord} #{shape}"
    end

    # Finds left-hand shapes. The reach limits come from data/instrument.json.
    class Fretboard
      extend T::Sig

      # A way to finger the stopped notes: where the hand sits, the worst stretch as
      # a share of its limit, what it costs, and whether it takes a barre.
      class Fingering < T::Struct
        const :position, Integer
        const :reach, Float
        const :cost, Float
        const :barre, T::Boolean, default: false
      end

      INSTRUMENT = T.let(
        JSON.parse(File.read(File.join(DATA, "instrument.json"))).freeze,
        T::Hash[String, T.untyped]
      )
      SCALE_MM = T.let(INSTRUMENT.fetch("scale_mm"), Integer)
      TUNINGS = T.let(
        INSTRUMENT
          .fetch("tunings")
          .transform_values { |names| names.map { |name| Theory::Pitch.parse(name).midi }.freeze }
          .freeze,
        T::Hash[String, T::Array[Integer]]
      )

      # Fingers, such as [1, 4] => how far apart they can be in millimeters.
      REACH_MM = T.let(
        INSTRUMENT
          .fetch("reach_mm")
          .transform_keys { |fingers| fingers.split("-").map(&:to_i) }
          .freeze,
        T::Hash[T::Array[Integer], Integer]
      )
      HIGHEST_VOICING_FRET = 12

      # How many notes make a chord sound full without being hard to hold.
      FULL_CHORDS = T.let(3..4, T::Range[Integer])
      SHAPE = T.let(/\A(x|\d{1,2})\z/i, Regexp)

      FINGERS = T.let([1, 2, 3, 4].freeze, T::Array[Integer])

      # How many to remember for one set of notes.
      MOST_GRIPS = 40

      # What a shape costs to hold.
      PER_FINGER = 0.15

      # Four fingers in one fret.
      CROWDED = 1.0
      BARRE = 0.3
      PER_BARRED_STRING = 0.1

      # Times the worst stretch, cubed so that easy ones cost next to nothing.
      STRETCH = 0.8
      STRETCH_POWER = 3

      # Above this fret the body is in the way.
      ABOVE_JOINT = 0.4
      PER_FRET_ABOVE_JOINT = 0.1

      # What a voicing costs on top of its shape.
      MISSING_ALTERED_FIFTH = 2.5

      # A second third or seventh, which sticks out.
      DOUBLED_TENDENCY = 0.5

      # Notes less than CLOSE apart below LOW, which blur.
      CROWDED_BASS = 0.6
      CLOSE = 5
      LOW = 48

      # More than an octave between two upper notes.
      WIDE_GAP = 0.4
      FULLNESS = T.let({3 => 0.35, 4 => 0.0}.freeze, T::Hash[Integer, Float])

      # Fewer than three notes or more than four.
      OTHER_FULLNESS = 0.6

      # For each fret above EASY_POSITION.
      PER_POSITION = 0.05
      EASY_POSITION = 2

      # Open strings with notes above MATCHING_FRET, for each fret.
      MIXED_COLOR = 0.08
      MATCHING_FRET = 5

      # Saved by each open string.
      OPEN_STRING = 0.12

      # What it costs to leave a chord tone out.
      MISSING = T.let(
        {third: 3.0, fourth: 3.0, seventh: 2.0, ninth: 1.5, root: 0.9, fifth: 0.3}.freeze,
        T::Hash[Symbol, Float]
      )

      T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
      attr_reader :open_strings

      T::Sig::WithoutRuntime.sig { returns(String) }
      attr_reader :tuning_name

      # A name from TUNINGS, or six pitches such as "D2,A2,D3,G3,B3,D4".
      T::Sig::WithoutRuntime.sig { params(name: String).returns(T::Array[Integer]) }
      def self.parse_tuning(name)
        known = TUNINGS[name]
        return known if known

        strings = name.split(",").map { |pitch| Theory::Pitch.parse(pitch).midi }
        return strings if strings.size == STRINGS

        raise(
          Error,
          "A tuning needs six pitches, sixth string " \
            "first, or one of: #{TUNINGS.keys.join(", ")}"
        )
      end

      # stretch is hand size: 1.1 for a large hand.
      T::Sig::WithoutRuntime.sig { params(tuning: String, stretch: Float, frets: Integer).void }
      def initialize(tuning: "standard", stretch: 1.0, frets: INSTRUMENT.fetch("frets"))
        @tuning_name = tuning
        @open_strings = T.let(self.class.parse_tuning(tuning), T::Array[Integer])
        @stretch = stretch
        @frets = frets
        @grips = T.let({}, T::Hash[T.untyped, T::Array[Shape]])
        @voicings = T.let({}, T::Hash[T.untyped, T::Array[Voicing]])
      end

      T::Sig::WithoutRuntime.sig { returns(T::Range[Integer]) }
      def range = T.must(open_strings.first)..(T.must(open_strings.last) + @frets)

      # Every way to hold these notes at once, easiest first. fixed pins a note to a
      # [string, fret] it already occupies.
      T::Sig::WithoutRuntime.sig do
        params(
          midis: T::Array[Integer],
          fixed: T::Hash[Integer, [Integer, Integer]]
        )
          .returns(T::Array[Shape])
      end
      def grips(midis, fixed: {})
        wanted = midis.uniq.sort
        return [] if wanted.size > open_strings.size

        @grips[[wanted, fixed]] ||= arrangements(wanted, fixed:)
          .flat_map { |places| shapes_at(places) }
          .sort_by(&:cost)
          .first(MOST_GRIPS)
      end

      T::Sig::WithoutRuntime.sig { params(midis: T::Array[Integer]).returns(T::Boolean) }
      def playable?(midis) = grips(midis).any?

      # Shapes for a chord symbol, best first. melody and bass are the pitches that
      # must be the highest and lowest notes.
      T::Sig::WithoutRuntime.sig do
        params(
          chord: Theory::Chord,
          melody: T.nilable(Theory::Pitch),
          bass: T.nilable(Theory::Pitch),
          sizes: T::Range[Integer],
          limit: Integer
        )
          .returns(T::Array[Voicing])
      end
      def voicings(chord, melody: nil, bass: nil, sizes: FULL_CHORDS, limit: MOST_GRIPS)
        melody, bass = melody&.midi, bass&.midi
        found = @voicings[[chord, melody, bass, sizes]] ||= shapes_for(chord, melody:, bass:, sizes:)
          .map { |shape| rate(shape, chord:, melody:) }
          .sort_by { |voicing| [voicing.cost, voicing.shape.to_s] }
        found.first(limit)
      end

      # Reads x32010 or x-10-12-12-12-10.
      T::Sig::WithoutRuntime.sig { params(text: String).returns(Shape) }
      def parse_shape(text)
        cells = text.match?(/[-\s]/) ? text.split(/[-\s]+/) : text.chars
        unless cells.size == STRINGS && cells.all? { |cell| cell.match?(SHAPE) }
          raise Error, "A shape needs six strings, such as x32010"
        end

        fixed = T.let({}, T::Hash[Integer, [Integer, Integer]])
        cells.zip(open_strings).each_with_index do |(cell, open), string|
          fixed[T.must(open) + cell.to_i] = [string, cell.to_i] unless cell.downcase == "x"
        end

        grips(fixed.keys, fixed:).first or raise(Error, "#{text} is outside what one hand can hold")
      end

      private

      # Millimeters between two frets, counting an open string as the first fret.
      T::Sig::WithoutRuntime.sig { params(one: Integer, other: Integer).returns(Float) }
      def distance(one, other)
        low, high = [one, other].sort.map { |fret| [fret, 1].max }
        string_left(T.must(low)) - string_left(T.must(high))
      end

      # Millimeters of string that still sound past a fret. An octave halves it.
      T::Sig::WithoutRuntime.sig { params(fret: Integer).returns(Float) }
      def string_left(fret) = SCALE_MM / 2.0 ** fret.fdiv(OCTAVE)

      # Every way to spread the notes over the strings, one note to a string.
      T::Sig::WithoutRuntime.sig do
        params(
          wanted: T::Array[Integer],
          fixed: T::Hash[Integer, [Integer, Integer]]
        )
          .returns(T::Array[T::Array[Place]])
      end
      def arrangements(wanted, fixed:)
        wanted.reduce(T.let([[]], T::Array[T::Array[Place]])) do |found, midi|
          found.flat_map do |taken|
            free_places(midi, taken:)
              .select { |_, string, fret| fixed.fetch(midi, [string, fret]) == [string, fret] }
              .map { |place| taken + [place] }
          end
        end
      end

      # Where a note can go while the other notes stay put.
      T::Sig::WithoutRuntime.sig { params(midi: Integer, taken: T::Array[Place]).returns(T::Array[Place]) }
      def free_places(midi, taken:)
        open_strings.each_with_index.filter_map do |open, string|
          fret = midi - open
          next unless fret.between?(0, @frets) && taken.none? { |_, used, _| used == string }

          [midi, string, fret] if within_reach?(taken, fret:)
        end
      end

      T::Sig::WithoutRuntime.sig { params(taken: T::Array[Place], fret: Integer).returns(T::Boolean) }
      def within_reach?(taken, fret:)
        stopped = [*taken.map(&:last), fret].select(&:positive?)
        stopped.empty? ||
          distance(
          T.must(stopped.min),
          T.must(stopped.max)
        ) <= reach_between(T.must(FINGERS.first), T.must(FINGERS.last))
      end

      T::Sig::WithoutRuntime.sig { params(finger: Integer, other: Integer).returns(Float) }
      def reach_between(finger, other) = REACH_MM.fetch([finger, other]) * @stretch

      # Finger assignments for a set of places: four separate fingers, or a barre.
      T::Sig::WithoutRuntime.sig { params(places: T::Array[Place]).returns(T::Array[Shape]) }
      def shapes_at(places)
        places = places.sort
        stopped = places.select { |_, _, fret| fret.positive? }
        stopped = stopped.map { |_, string, fret| [fret, string] }.sort
        if stopped.empty?
          return [Shape.new(places:, position: nil, cost: 0.0, reach: 0.0, barre: false)]
        end

        high = stopped.sum { |fret, _| above_joint(fret) }
        (fingered(stopped) + barred(stopped, places:)).map do |held|
          cost = held.cost + STRETCH * held.reach ** STRETCH_POWER + high
          Shape.new(places:, position: held.position, cost:, reach: held.reach, barre: held.barre)
        end
      end

      # What it costs to stop a fret past the neck joint.
      T::Sig::WithoutRuntime.sig { params(fret: Integer).returns(Float) }
      def above_joint(fret)
        fret > NECK_JOINT ? ABOVE_JOINT + PER_FRET_ABOVE_JOINT * (fret - NECK_JOINT) : 0.0
      end

      T::Sig::WithoutRuntime.sig { params(stopped: T::Array[[Integer, Integer]]).returns(T::Array[Fingering]) }
      def fingered(stopped)
        return [] if stopped.size > FINGERS.size

        frets = stopped.map(&:first)
        crowded = stopped.size == FINGERS.size && frets.uniq.one? ? CROWDED : 0
        FINGERS.combination(stopped.size).filter_map do |fingers|
          reach = worst_stretch(fingers.zip(frets)) or next
          Fingering.new(
            position: [T.must(frets.first) - T.must(fingers.first) + 1, 1].max,
            reach:,
            cost: PER_FINGER * stopped.size + crowded
          )
        end
      end

      T::Sig::WithoutRuntime.sig do
        params(
          stopped: T::Array[[Integer, Integer]],
          places: T::Array[Place]
        )
          .returns(T::Array[Fingering])
      end
      def barred(stopped, places:)
        low = T.must(stopped.first).first
        bar, rest = stopped.partition { |fret, _| fret == low }
        strings = Range.new(*bar.map(&:last).minmax)
        return [] if bar.size < 2 || rest.size >= FINGERS.size || open_under?(strings, places:)

        cost = BARRE + PER_BARRED_STRING * strings.count + PER_FINGER * rest.size
        FINGERS.drop(1).combination(rest.size).filter_map do |fingers|
          reach = worst_stretch([[1, low], *fingers.zip(rest.map(&:first))])
          Fingering.new(position: low, reach:, cost:, barre: true) if reach
        end
      end

      # A finger across the strings would stop an open one.
      T::Sig::WithoutRuntime.sig { params(strings: T::Range[Integer], places: T::Array[Place]).returns(T::Boolean) }
      def open_under?(strings, places:)
        places.any? { |_, string, fret| fret.zero? && strings.cover?(string) }
      end

      # The worst stretch between two fingers as a share of its limit, or nil when a
      # hand can't make it. Takes [finger, fret] pairs.
      T::Sig::WithoutRuntime.sig { params(fingers: T::Array[T.untyped]).returns(T.nilable(Float)) }
      def worst_stretch(fingers)
        stretches = fingers.combination(2).map { |(finger, fret), (other, other_fret)|
          distance(fret, other_fret) / reach_between(finger, other)
        }
        worst = stretches.max || 0.0
        worst if worst <= 1
      end

      T::Sig::WithoutRuntime.sig do
        params(
          chord: Theory::Chord,
          melody: T.nilable(Integer),
          bass: T.nilable(Integer),
          sizes: T::Range[Integer]
        )
          .returns(
            T::Array[Shape]
          )
      end
      def shapes_for(chord, melody:, bass:, sizes:)
        sets = T.let([[]], T::Array[T::Array[Place]])
        open_strings.each_with_index do |open, string|
          places = notes_on(open, chord:, melody:, bass:).map { |midi| [midi, string, midi - open] }
          growing = sets.reject { |taken| taken.size == sizes.max }
          sets += growing.flat_map { |taken| extensions(taken, places:) }
        end

        sets
          .select { |places| sizes.cover?(places.size) && outlines?(places, chord:, melody:, bass:) }
          .filter_map { |places| shapes_at(places).min_by(&:cost) }
      end

      # The same notes with one more, for each place that adds a new pitch within reach.
      T::Sig::WithoutRuntime.sig do
        params(taken: T::Array[Place], places: T::Array[Place]).returns(T::Array[T::Array[Place]])
      end
      def extensions(taken, places:)
        pitches = taken.map(&:first)
        added = places.select { |midi, _, fret|
          !pitches.include?(midi) &&
            within_reach?(taken, fret:)
        }
        added.map { |place| taken + [place] }
      end

      # The notes on one string that belong in a voicing.
      T::Sig::WithoutRuntime.sig do
        params(
          open: Integer,
          chord: Theory::Chord,
          melody: T.nilable(Integer),
          bass: T.nilable(Integer)
        )
          .returns(
            T::Array[Integer]
          )
      end
      def notes_on(open, chord:, melody:, bass:)
        highest = open + (melody ? [HIGHEST_VOICING_FRET, @frets].max : HIGHEST_VOICING_FRET)
        highest = [highest, melody].min if melody
        lowest = [open, bass || open].max
        asked_for = [melody, bass]
        (lowest..highest).select do |midi|
          pitch_class = midi % OCTAVE
          chord.include?(pitch_class) || pitch_class == chord.bass_pc || asked_for.include?(midi)
        end
      end

      # Whether the outside notes are the ones asked for.
      T::Sig::WithoutRuntime.sig do
        params(
          places: T::Array[Place],
          chord: Theory::Chord,
          melody: T.nilable(Integer),
          bass: T.nilable(Integer)
        )
          .returns(
            T::Boolean
          )
      end
      def outlines?(places, chord:, melody:, bass:)
        midis = places.map(&:first)
        low, high = T.must(midis.min), T.must(midis.max)
        # A bass outside the chord, as in G/C, belongs at the bottom and nowhere else.
        strangers = midis.reject { |midi| chord.include?(midi % OCTAVE) } - [low, melody]
        right_bass = bass ? low == bass : low % OCTAVE == chord.bass_pc
        strangers.empty? && right_bass && (melody.nil? || high == melody)
      end

      T::Sig::WithoutRuntime.sig {
        params(shape: Shape, chord: Theory::Chord, melody: T.nilable(Integer)).returns(Voicing)
      }
      def rate(shape, chord:, melody:)
        midis = shape.midis
        present = midis.map { |midi| midi % OCTAVE }
        missing = chord.tones.reject { |tone| present.include?(tone.pitch_class) }
        cost = shape.cost
        cost += missing.sum { |tone|
          tone.altered_fifth? ? MISSING_ALTERED_FIFTH : MISSING.fetch(tone.role)
        }
        cost += doubled_tendencies(midis - [melody], chord:)
        cost += spacing(midis)
        cost += FULLNESS.fetch(midis.size, OTHER_FULLNESS)
        cost += neck_cost(shape)
        cost -= OPEN_STRING * shape.open_strings
        Voicing.new(chord:, shape:, missing: missing.map(&:role), cost: cost.to_f)
      end

      # Thirds, sevenths and altered notes want to move somewhere, and shouldn't be doubled.
      T::Sig::WithoutRuntime.sig {
        params(midis: T::Array[Integer], chord: Theory::Chord).returns(T.any(Integer, Float))
      }
      def doubled_tendencies(midis, chord:)
        counts = midis.map { |midi| midi % OCTAVE }.tally
        counts.sum do |pitch_class, count|
          chord.tone(pitch_class)&.essential? ? DOUBLED_TENDENCY * (count - 1) : 0
        end
      end

      # Close intervals low down blur, so it asks for a fourth or more below C3. Above the
      # bass, more than an octave leaves a hole.
      T::Sig::WithoutRuntime.sig { params(midis: T::Array[Integer]).returns(T.any(Integer, Float)) }
      def spacing(midis)
        blurred = Common::Neighbors.in(midis).count { |low, high| low < LOW && high - low < CLOSE }
        holes = Common::Neighbors.in(midis.drop(1)).count { |low, high| high - low > OCTAVE }
        CROWDED_BASS * blurred + WIDE_GAP * holes
      end

      # Prefers the low positions, and avoids mixing open strings with high stopped
      # notes unless something else asks for it, since the tone colors don't match.
      T::Sig::WithoutRuntime.sig { params(shape: Shape).returns(Float) }
      def neck_cost(shape)
        position = shape.position or return 0.0

        highest = T.must(shape.places.map(&:last).max)
        mixed = if shape.open_strings.positive? && highest > MATCHING_FRET
          MIXED_COLOR * (highest - MATCHING_FRET)
        else
          0
        end

        PER_POSITION * [position - EASY_POSITION, 0].max + mixed
      end
    end
  end
end
