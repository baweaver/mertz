# typed: strict
# frozen_string_literal: true

module Mertz
  module Harmonizing
    # A way to connect two chords, and the musical styles it suits.
    class Strategy < T::Struct
      const :name, Symbol
      const :summary, String
      const :styles, T::Array[Symbol]
    end

    # The chords to pass through. penalty may charge extra for a pair of voicings
    # that misses the point of the strategy, such as a bass that leaps when it
    # should walk. It gets the voicings before and after, and which change it is.
    class Route < T::Struct
      Penalty = T.type_alias {
        T
          .proc
          .params(before: Guitar::Voicing, after: Guitar::Voicing, change: Integer)
          .returns(Numeric)
      }

      const :through, T::Array[Theory::Chord], default: []
      const :penalty, T.nilable(Penalty)
    end

    # A playable route from one chord to another.
    class Blend < T::Struct
      extend T::Sig

      # What the voices do at one change.
      class Step < T::Struct
        const :held, T::Array[String]
        const :moved, T::Array[String]
      end

      const :strategy, Strategy
      const :voicings, T::Array[Guitar::Voicing]
      const :cost, Float

      T::Sig::WithoutRuntime.sig { returns(T::Array[Theory::Chord]) }
      def chords = voicings.map(&:chord)

      # What each voice does at each change, ready to print.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Step]) }
      def steps
        Common::Neighbors.in(voicings).map do |before, after|
          held, moved = Theory::VoiceLeading.moves(from: before.midis, to: after.midis).partition(&:held?)
          Step.new(
            held: held.map { |move| after.chord.spell(move.to).to_s }.uniq,
            moved: moved.map { |move|
              "#{before.chord.spell(move.from)} to #{after.chord.spell(move.to)}"
            }
          )
        end
      end
    end

    # Finds playable ways to get from one chord to another.
    class Blender
      extend T::Sig

      STYLES = T.let(%i[baroque classical romantic jazz folk].freeze, T::Array[Symbol])

      STRATEGIES = T.let(
        [
          Strategy.new(
            name: :common_tones,
            summary: "Hold the notes both chords share and move the rest as little as possible.",
            styles: STYLES
          ),
          Strategy.new(
            name: :suspension,
            summary: "Keep one note of the first chord into the second, then let it fall by step.",
            styles: %i[baroque classical romantic]
          ),
          Strategy.new(
            name: :stepwise_bass,
            summary: "Walk the bass through the scale and give each step an inversion.",
            styles: %i[baroque classical romantic folk]
          ),
          Strategy.new(
            name: :bass_run,
            summary: "Hold the first chord on top while the bass walks to the next root.",
            styles: %i[folk classical romantic]
          ),
          Strategy.new(
            name: :applied_dominant,
            summary: "Put the dominant seventh of the second chord in front of it.",
            styles: STYLES
          ),
          Strategy.new(
            name: :leading_tone_diminished,
            summary: "Use the diminished seventh a semitone below the second chord.",
            styles: %i[baroque classical romantic jazz]
          ),
          Strategy.new(
            name: :two_five,
            summary: "Approach through the second chord's own ii and V.",
            styles: %i[jazz classical romantic]
          ),
          Strategy.new(
            name: :tritone_substitute,
            summary: "Swap the dominant for the seventh chord a semitone above the target.",
            styles: %i[jazz]
          ),
          Strategy.new(
            name: :common_tone_diminished,
            summary: "Color the second chord with the diminished seventh that shares its root.",
            styles: %i[romantic jazz]
          ),
          Strategy.new(
            name: :chromatic_line,
            summary: "Slide one voice by semitones while the others stay put.",
            styles: %i[romantic jazz folk]
          ),
          Strategy.new(
            name: :pedal,
            summary: "Keep the first bass note ringing under " \
              "the second chord, then let the bass move.",
            styles: %i[baroque romantic folk]
          )
        ].freeze,
        T::Array[Strategy]
      )

      # Shapes to try for each chord.
      CANDIDATES = 30

      # Passing notes in a walking bass.
      LONGEST_WALK = 3

      # Semitones that a chromatic line can fill.
      LINE_GAPS = T.let(2..4, T::Range[Integer])

      # Semitones between two notes of a walking bass, at most.
      WALKING_STEP = 3

      # What it costs a route to miss the point of its strategy.
      BROKEN_WALK = 2.5
      BROKEN_LINE = 3
      LOST_PEDAL = 3
      LOST_SUSPENSION = 4

      COST_DIGITS = 2

      # What a change between two shapes costs.

      # For each semitone a voice moves and each fret the hand moves.
      MOVEMENT = 0.12

      # A different number of notes.
      CHANGED_SIZE = 0.3

      # Parallel fifths or octaves outside.
      PARALLELS = 1.0

      # A leading tone or seventh that goes nowhere.
      UNRESOLVED = 0.5

      # Saved for each finger that stays put.
      SAME_PLACE = 0.1

      # Semitones above the bass => the number a figured bass gives it.
      FIGURES = T.let([8, 9, 9, 3, 3, 4, 5, 5, 6, 6, 7, 7].freeze, T::Array[Integer])

      T::Sig::WithoutRuntime.sig {
        params(fretboard: Guitar::Fretboard, key: T.nilable(Theory::Key), voices: T::Range[Integer]).void
      }
      def initialize(fretboard: Guitar::Fretboard.new, key: nil, voices: Guitar::Fretboard::FULL_CHORDS)
        @fretboard = fretboard
        @key = key
        @voices = voices
        @changes = T.let({}.compare_by_identity, T::Hash[Guitar::Voicing, T::Hash[Guitar::Voicing, Float]])
      end

      # Routes from one chord to the other, easiest first, one for each strategy that
      # applies. Pass shapes to pin down how the outer chords are already fingered.
      T::Sig::WithoutRuntime.sig do
        params(
          from: Theory::Chord,
          to: Theory::Chord,
          only: T.nilable(T::Array[Symbol]),
          style: T.nilable(Symbol),
          from_shape: T.nilable(Guitar::Shape),
          to_shape: T.nilable(Guitar::Shape)
        )
          .returns(T::Array[Blend])
      end
      def blend(from:, to:, only: nil, style: nil, from_shape: nil, to_shape: nil)
        key = @key || Theory::Key.around([from, to])
        blends = strategies(only:, style:).filter_map do |strategy|
          routes = routes_for(strategy.name, from:, to:, key:)
          played = routes.filter_map { |route|
            chords = [from, *route.through, to]
            play(chords, strategy:, penalty: route.penalty, from_shape:, to_shape:)
          }
          played.min_by(&:cost)
        end

        blends.sort_by(&:cost)
      end

      private

      T::Sig::WithoutRuntime.sig do
        params(only: T.nilable(T::Array[Symbol]), style: T.nilable(Symbol))
          .returns(T::Array[Strategy])
      end
      def strategies(only:, style:)
        STRATEGIES.select do |strategy|
          (only.nil? || only.include?(strategy.name)) &&
            (style.nil? || strategy.styles.include?(style))
        end
      end

      T::Sig::WithoutRuntime.sig {
        params(name: Symbol, from: Theory::Chord, to: Theory::Chord, key: Theory::Key).returns(T::Array[Route])
      }
      def routes_for(name, from:, to:, key:)
        case name
        when :suspension
          suspension(from:, to:)
        when :stepwise_bass
          stepwise_bass(from:, to:, key:)
        when :bass_run
          bass_run(from:, to:, key:)
        when :chromatic_line
          chromatic_line(from:, to:, key:)
        when :pedal
          pedal(from:, to:, key:)
        else
          borrowed(name, from:, to:)
        end
      end

      # Routes through chords from outside the key, or straight there for common tones.
      T::Sig::WithoutRuntime.sig {
        params(name: Symbol, from: Theory::Chord, to: Theory::Chord).returns(T::Array[Route])
      }
      def borrowed(name, from:, to:)
        case name
        when :applied_dominant
          applied_dominant(from:, to:)
        when :leading_tone_diminished
          leading_tone_diminished(from:, to:)
        when :two_five
          two_five(from:, to:)
        when :tritone_substitute
          tritone_substitute(to:)
        when :common_tone_diminished
          common_tone_diminished(to:)
        else
          [Route.new]
        end
      end

      # --- the strategies ----------------------------------------------------------

      # A note that isn't in the second chord may fall into it by one or two semitones.
      T::Sig::WithoutRuntime.sig { params(from: Theory::Chord, to: Theory::Chord).returns(T::Array[Route]) }
      def suspension(from:, to:)
        late = from.tones.map(&:pitch_class).reject { |pitch_class|
          to.include?(pitch_class) || pitch_class == to.bass_pc
        }
        late.product([1, 2]).filter_map do |held, fall|
          resolution = to.tone((held - fall) % OCTAVE)
          next if resolution.nil? || (to.inverted? && resolution.pitch_class == to.bass_pc)

          figures = "(#{figure(held, over: to)}-#{figure(resolution.pitch_class, over: to)})"
          replaced = resolution.pitch_class unless resolution.role == :root
          middle = to.altering(drop: replaced, add: T.must(from.tone(held)).fifths, symbol: figures)
          Route.new(through: [middle], penalty: suspension_penalty(held, fall:))
        end
      end

      # The held note has to stay in its own voice, and then fall in it.
      T::Sig::WithoutRuntime.sig { params(held: Integer, fall: Integer).returns(Route::Penalty) }
      def suspension_penalty(held, fall:)
        lambda do |before, after, change|
          step = change.zero? ? 0 : fall
          voices = before.midis.select { |midi| midi % OCTAVE == held }
          carried = voices.any? { |midi| after.midis.include?(midi - step) }
          carried ? 0 : LOST_SUSPENSION
        end
      end

      T::Sig::WithoutRuntime.sig { params(pitch_class: Integer, over: Theory::Chord).returns(Integer) }
      def figure(pitch_class, over:) = FIGURES.fetch((pitch_class - over.bass_pc) % OCTAVE)

      T::Sig::WithoutRuntime.sig {
        params(from: Theory::Chord, to: Theory::Chord, key: Theory::Key).returns(T::Array[Route])
      }
      def stepwise_bass(from:, to:, key:)
        walks(from:, to:, key:).filter_map do |up, passing|
          line = [from.bass_pc, *passing, to.bass_pc]
          through = T.must(Theory::RuleOfTheOctave.harmonize(line, key:)[1..-2])
          unless through.include?(from) || through.include?(to)
            Route.new(through:, penalty: walking_penalty(up:))
          end
        end
      end

      T::Sig::WithoutRuntime.sig {
        params(from: Theory::Chord, to: Theory::Chord, key: Theory::Key).returns(T::Array[Route])
      }
      def bass_run(from:, to:, key:)
        walks(from:, to:, key:).map do |up, passing|
          through = passing.map { |pitch_class|
            Theory::Chord.new(root: from.root, quality: from.quality, bass: key.spell(pitch_class))
          }
          Route.new(through:, penalty: walking_penalty(up:))
        end
      end

      # The scale notes strictly between two basses, going up and going down, where
      # there are few enough to walk.
      T::Sig::WithoutRuntime.sig do
        params(
          from: Theory::Chord,
          to: Theory::Chord,
          key: Theory::Key
        )
          .returns(T::Array[[T::Boolean, T::Array[Integer]]])
      end
      def walks(from:, to:, key:)
        [true, false].filter_map do |up|
          distance = (up ? to.bass_pc - from.bass_pc : from.bass_pc - to.bass_pc) % OCTAVE
          distance = OCTAVE if distance.zero?
          between = (1...distance).map { |step| (from.bass_pc + (up ? step : -step)) % OCTAVE }
          passing = between & key.line(up:)
          [up, passing] if passing.size.between?(1, LONGEST_WALK)
        end
      end

      # Charges a bass that leaps or turns back instead of walking.
      T::Sig::WithoutRuntime.sig { params(up: T::Boolean).returns(Route::Penalty) }
      def walking_penalty(up:)
        lambda do |before, after, _change|
          step = after.midis.first - before.midis.first
          step.abs <= WALKING_STEP && step.positive? == up ? 0 : BROKEN_WALK
        end
      end

      T::Sig::WithoutRuntime.sig { params(from: Theory::Chord, to: Theory::Chord).returns(T::Array[Route]) }
      def applied_dominant(from:, to:) = through_inversions(dominant_of(to), from:)

      T::Sig::WithoutRuntime.sig { params(from: Theory::Chord, to: Theory::Chord).returns(T::Array[Route]) }
      def leading_tone_diminished(from:, to:)
        through_inversions(chord_above(to, :major_seventh, quality: :diminished7), from:)
      end

      T::Sig::WithoutRuntime.sig { params(from: Theory::Chord, to: Theory::Chord).returns(T::Array[Route]) }
      def two_five(from:, to:)
        two = chord_above(to, :major_second, quality: to.quality.minor? ? :half_diminished7 : :minor7)
        five = dominant_of(to)
        return [] if from.root == five.root

        opening = from.root == two.root ? [] : [two]
        root, third, fifth, = five.pitch_classes
        [root, third, fifth].map { |bass| Route.new(through: [*opening, five.over(T.must(bass))]) }
      end

      T::Sig::WithoutRuntime.sig { params(to: Theory::Chord).returns(T::Array[Route]) }
      def tritone_substitute(to:)
        [Route.new(through: [chord_above(to, :minor_second, quality: :dominant7)])]
      end

      # A sharp ninth above the root is the diminished chord whose top note is the
      # root itself. It only leads to a chord with a major third.
      T::Sig::WithoutRuntime.sig { params(to: Theory::Chord).returns(T::Array[Route]) }
      def common_tone_diminished(to:)
        return [] unless to.tones.any? { |tone| tone.semitones == Theory::Interval[:major_third].semitones }

        sharp_second = to.root + Theory::Interval[:major_second].fifths + Theory::SHARP
        [
          Route.new(
            through: [Theory::Chord.build(root: sharp_second, quality: :diminished7).over(to.root_pc)]
          )
        ]
      end

      # Fills a gap of two to four semitones between a tone of each chord.
      T::Sig::WithoutRuntime.sig {
        params(from: Theory::Chord, to: Theory::Chord, key: Theory::Key).returns(T::Array[Route])
      }
      def chromatic_line(from:, to:, key:)
        from.tones.product(to.tones).filter_map do |start, finish|
          gap = shortest_way(from: start.pitch_class, to: finish.pitch_class)
          next unless LINE_GAPS.cover?(gap.abs)

          direction = gap.positive? ? 1 : -1
          line = (1..gap.abs).map { |step| (start.pitch_class + step * direction) % OCTAVE }
          through = chords_along(line, from:, moving: start, key:)
          next if through.size < line.size - 1 || (through & [from, to]).any?

          Route.new(through:, penalty: line_penalty(line, direction:))
        end
      end

      # The chords that a moving tone makes with the ones that stay. A moving root leaves
      # the old one behind in the bass.
      T::Sig::WithoutRuntime.sig do
        params(
          line: T::Array[Integer],
          from: Theory::Chord,
          moving: Theory::ChordTone,
          key: Theory::Key
        )
          .returns(T::Array[Theory::Chord])
      end
      def chords_along(line, from:, moving:, key:)
        staying = from.pitch_classes
        staying -= [moving.pitch_class] unless moving.role == :root
        line.first(line.size - 1).filter_map { |note|
          Theory::Chord.identify(staying + [note], bass: from.bass_pc, signature: key.signature)
        }
      end

      T::Sig::WithoutRuntime.sig { params(line: T::Array[Integer], direction: Integer).returns(Route::Penalty) }
      def line_penalty(line, direction:)
        lambda do |before, after, change|
          voices = after.midis.select { |midi| midi % OCTAVE == line[change] }
          kept = voices.any? { |midi| before.midis.include?(midi - direction) }
          kept ? 0 : BROKEN_LINE
        end
      end

      T::Sig::WithoutRuntime.sig {
        params(from: Theory::Chord, to: Theory::Chord, key: Theory::Key).returns(T::Array[Route])
      }
      def pedal(from:, to:, key:)
        return [] if from.bass_pc == to.bass_pc

        penalty = lambda do |before, after, change|
          change.zero? && before.midis.first != after.midis.first ? LOST_PEDAL : 0
        end

        [Route.new(through: [to.over(from.bass_pc, signature: key.signature)], penalty:)]
      end

      T::Sig::WithoutRuntime.sig { params(chord: Theory::Chord).returns(Theory::Chord) }
      def dominant_of(chord) = chord_above(chord, :perfect_fifth, quality: :dominant7)

      T::Sig::WithoutRuntime.sig {
        params(chord: Theory::Chord, interval: Symbol, quality: Symbol).returns(Theory::Chord)
      }
      def chord_above(chord, interval, quality:)
        Theory::Chord.build(root: chord.root + Theory::Interval[interval].fifths, quality:)
      end

      # One route for each inversion of a chord, unless it only repeats the first chord.
      T::Sig::WithoutRuntime.sig { params(chord: Theory::Chord, from: Theory::Chord).returns(T::Array[Route]) }
      def through_inversions(chord, from:)
        return [] if from.root == chord.root

        chord.pitch_classes.map { |bass| Route.new(through: [chord.over(bass)]) }
      end

      # Semitones from one pitch class to another, up or down, whichever is nearer.
      T::Sig::WithoutRuntime.sig { params(from: Integer, to: Integer).returns(Integer) }
      def shortest_way(from:, to:) = (to - from + OCTAVE / 2) % OCTAVE - OCTAVE / 2

      # --- fingering ---------------------------------------------------------------

      # The cheapest fingering for a whole progression.
      T::Sig::WithoutRuntime.sig do
        params(
          chords: T::Array[Theory::Chord],
          strategy: Strategy,
          penalty: T.nilable(Route::Penalty),
          from_shape: T.nilable(Guitar::Shape),
          to_shape: T.nilable(Guitar::Shape)
        )
          .returns(T.nilable(Blend))
      end
      def play(chords, strategy:, penalty:, from_shape:, to_shape:)
        options = chords.map { |chord| @fretboard.voicings(chord, sizes: @voices, limit: CANDIDATES) }
        options[0] = [pinned(T.must(chords.first), shape: from_shape)] if from_shape
        options[-1] = [pinned(T.must(chords.last), shape: to_shape)] if to_shape
        return if options.any?(&:empty?)

        cost, voicings = Common::CheapestPath.find(options) do |path, voicing|
          before = path.last or next voicing.cost

          voicing.cost +
            change(from: before, to: voicing) +
            (penalty&.call(before, voicing, path.size - 1) ||
              0)
        end

        Blend.new(strategy:, voicings:, cost: cost.to_f.round(COST_DIGITS).to_f)
      end

      T::Sig::WithoutRuntime.sig { params(chord: Theory::Chord, shape: Guitar::Shape).returns(Guitar::Voicing) }
      def pinned(chord, shape:) = Guitar::Voicing.new(chord:, shape:, missing: [], cost: shape.cost)

      # What it takes to get from one shape to the next. The same pairs come up often.
      T::Sig::WithoutRuntime.sig { params(from: Guitar::Voicing, to: Guitar::Voicing).returns(Float) }
      def change(from:, to:)
        known = @changes[from] ||= {}.compare_by_identity
        known[to] ||= measure(from:, to:)
      end

      # The bass counts twice, since it is the voice people hear leap.
      T::Sig::WithoutRuntime.sig { params(from: Guitar::Voicing, to: Guitar::Voicing).returns(Float) }
      def measure(from:, to:)
        position, next_position = from.shape.position, to.shape.position
        shift = position && next_position ? (position - next_position).abs : 0
        bass = (T.must(from.midis.first) - T.must(to.midis.first)).abs
        cost = MOVEMENT * (Theory::VoiceLeading.distance(from: from.midis, to: to.midis) + shift + bass)
        cost += CHANGED_SIZE if from.midis.size != to.midis.size
        cost += PARALLELS if Theory::VoiceLeading.parallel?(from: from.midis, to: to.midis)
        cost += UNRESOLVED * unresolved(from:, to:)
        cost - SAME_PLACE * (from.shape.places & to.shape.places).size
      end

      # In a dominant or diminished chord the third wants to rise a semitone and the
      # seventh wants to fall by step. Counts the ones that the next chord ignores.
      T::Sig::WithoutRuntime.sig { params(from: Guitar::Voicing, to: Guitar::Voicing).returns(Integer) }
      def unresolved(from:, to:)
        falls_a_fifth = to.chord.root == from.chord.root - 1
        return 0 unless falls_a_fifth || from.chord.quality.kind == "diminished-seventh"

        from.midis.count do |midi|
          tone = from.chord.tone(midi % OCTAVE) or next false
          if tone.semitones == Theory::Interval[:major_third].semitones
            to.chord.include?((midi + 1) % OCTAVE) && !to.midis.include?(midi + 1)
          elsif tone.role == :seventh
            ([midi, midi - 1, midi - 2] & to.midis).empty?
          end
        end
      end
    end
  end
end
