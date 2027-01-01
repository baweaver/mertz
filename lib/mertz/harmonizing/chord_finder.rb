# typed: strict
# frozen_string_literal: true

module Mertz
  module Harmonizing
    # A sounding note that a chord doesn't explain, and what it does there.
    class Embellishment < T::Struct
      const :note, Scores::Note
      const :kind, Symbol
    end

    # A chord over a stretch of music. margin is how far it beat the best chord with
    # a different root. embellishments are the sounding notes it doesn't explain.
    class Harmony < T::Struct
      extend T::Sig

      # Against human analyses, clear labels were right 94% of the time, likely ones
      # 78% and unsure ones 48%. See the README.
      CLEAR_MARGIN = 0.40
      LIKELY_MARGIN = 0.12

      const :bar, Scores::Bar
      const :onset, Rational
      const :duration, Rational
      const :chord, Theory::Chord
      const :margin, Float, default: 1.0
      const :alternatives, T::Array[Theory::Chord], default: []
      const :embellishments, T::Array[Embellishment], default: []

      T::Sig::WithoutRuntime.sig { returns(Symbol) }
      def confidence
        return :clear if margin >= CLEAR_MARGIN

        margin >= LIKELY_MARGIN ? :likely : :unsure
      end

      T::Sig::WithoutRuntime.sig { returns(Rational) }
      def finish = onset + duration

      # The beat it starts on, counting from 1.
      T::Sig::WithoutRuntime.sig { returns(Rational) }
      def beat = (onset - bar.start) / bar.beat_length + 1
    end

    # Names the chord under a stretch of music by comparing it with every chord it
    # could be, after Pardo and Birmingham's HarmAn: reward the notes a chord
    # explains, subtract the notes it doesn't, subtract the tones that never sound.
    # https://doi.org/10.1162/014892602760137167
    #
    # The weights were fitted to 27,000 chords labeled by people and checked on
    # 22,000 others. Change them only with a test set at hand.
    class ChordFinder
      extend T::Sig

      # For each note the chord doesn't contain.
      UNEXPLAINED = 0.28

      # A tone with a smaller share of the sound counts as absent.
      HEARD = 0.04

      # When the root is the lowest note for the whole stretch.
      BASS = 0.05

      # When the root is the lowest note at the start.
      FIRST_BASS = 0.02

      # Times the share of the chord that fits the key signature.
      IN_KEY = 0.27

      # How much a note held from earlier counts, where a downbeat is 1.
      HELD_OVER = 0.8

      # What it costs a chord when one of its tones never sounds.
      ABSENT = T.let(
        {root: 0.23, third: 0.26, fifth: 0.19, seventh: 0.46}.freeze,
        T::Hash[Symbol, Float]
      )

      # The chords it knows, with a handicap for the rarer ones.
      TYPES = T.let(
        {
          major: 0.0,
          minor: -0.02,
          dominant7: -0.01,
          diminished: -0.11,
          half_diminished7: -0.18,
          diminished7: -0.07,
          minor7: -0.20,
          major7: -0.30,
          augmented: -0.27
        }.freeze,
        T::Hash[Symbol, Float]
      )

      # What a new chord inside a bar has to win back. A solo line spells its chords
      # out one note at a time, so it takes more to show that one has changed.
      CHANGE_COST = 0.3
      LINE_CHANGE_COST = 0.6

      # How many other readings to report.
      ALTERNATIVES = 2
      MARGIN_DIGITS = 3

      # One chord to compare with. absent is what each missing tone costs.
      class Template < T::Struct
        const :root_pc, Integer
        const :quality, Theory::Quality
        const :pitch_classes, T::Array[Integer]
        const :absent, T::Hash[Integer, Float]
        const :handicap, Float
      end

      # A template and how well it fits.
      class Match < T::Struct
        const :template, Template
        const :fit, Float
      end

      # What is heard in a stretch of music, as shares of the whole for each pitch class.
      class Sound < T::Struct
        const :all, T::Array[Float]
        const :bass, T::Array[Float]
        const :first_bass, Integer
        const :scale, T::Array[Integer]
      end

      T::Sig::WithoutRuntime.sig {
        params(quality: Theory::Quality, root_pc: Integer, handicap: Float).returns(Template)
      }
      def self.template(quality, root_pc:, handicap:)
        chord = Theory::Chord.build(root: Theory::Fifths.nearest(root_pc), quality:)
        absent = chord.tones.to_h { |tone| [tone.pitch_class, ABSENT.fetch(tone.role)] }
        Template.new(root_pc:, quality:, pitch_classes: chord.pitch_classes, absent:, handicap:)
      end

      TEMPLATES = T.let(
        TYPES
          .flat_map { |name, handicap|
            (0...OCTAVE).map { |root_pc| template(Theory::QUALITIES.fetch(name), root_pc:, handicap:) }
          }
          .freeze,
        T::Array[Template]
      )

      T::Sig::WithoutRuntime.sig { params(score: Scores::Score).void }
      def initialize(score)
        @score = score
        @change_cost = T.let(score.single_line? ? LINE_CHANGE_COST : CHANGE_COST, Float)
        @ranks = T.let({}, T::Hash[[Rational, Rational], T::Array[Match]])
        @voices = T.let(voices, T::Hash[T::Array[String], T::Array[Scores::Note]])
        @changes = T.let(join_repeats(score.bars.flat_map { |bar| split(bar) }), T::Array[Harmony])
      end

      # Every chord change, cutting each bar wherever a new chord earns its place.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Harmony]) }
      attr_reader :changes

      # One chord for each bar: the one that lasts longest inside it.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Harmony]) }
      def measures
        changes.group_by(&:bar).map do |bar, found|
          by_root = found.group_by { |harmony| harmony.chord.root_pc }.values
          longest = T.must(by_root.max_by { |same| same.sum(&:duration) })
          main = T.must(longest.max_by(&:duration))
          Harmony.new(
            bar:,
            onset: bar.start,
            duration: bar.length,
            chord: main.chord,
            margin: main.margin,
            alternatives: main.alternatives,
            embellishments: main.embellishments
          )
        end
      end

      # The chord for any stretch of time, or nil when nothing sounds.
      T::Sig::WithoutRuntime.sig { params(from: Rational, to: Rational).returns(T.nilable(Harmony)) }
      def between(from:, to:)
        # The best chord on each root.
        best, *others = rank(from:, to:).uniq { |match| match.template.root_pc }
        rival = others.first
        return unless best && rival

        bar = @score.bar_at(from)
        chord = name(best.template, bar:, from:)
        Harmony.new(
          bar:,
          onset: from,
          duration: to - from,
          chord:,
          margin: (best.fit - rival.fit).round(MARGIN_DIGITS).to_f,
          alternatives: others.first(ALTERNATIVES).map { |match| name(match.template, bar:, from:) },
          embellishments: embellishments(chord, from:, to:)
        )
      end

      private

      # Every template for a stretch of music, best fit first.
      T::Sig::WithoutRuntime.sig { params(from: Rational, to: Rational).returns(T::Array[Match]) }
      def rank(from:, to:)
        @ranks[[from, to]] ||= begin
          sound = listen(from:, to:)
          sound ? TEMPLATES
            .map { |template|
              Match.new(template:, fit: fit(template, sound:))
            }
            .sort_by { |match|
              -match.fit
            } : []
        end
      end

      T::Sig::WithoutRuntime.sig { params(template: Template, sound: Sound).returns(Float) }
      def fit(template, sound:)
        explained = template.pitch_classes.sum { |pitch_class| T.must(sound.all[pitch_class]) }
        absent = template.absent.sum { |pitch_class, cost|
          T.must(sound.all[pitch_class]) > HEARD ? 0 : cost
        }
        in_key = (template.pitch_classes & sound.scale).size / template.pitch_classes.size.to_f
        explained -
          UNEXPLAINED *
          (1 - explained) -
          absent +
          template.handicap +
          IN_KEY *
          in_key +
          BASS *
          T.must(sound.bass[template.root_pc]) +
          (sound.first_bass == template.root_pc ? FIRST_BASS : 0)
      end

      # How much each pitch class matters here: how long it sounds, with strong beats
      # counting for more.
      T::Sig::WithoutRuntime.sig { params(from: Rational, to: Rational).returns(T.nilable(Sound)) }
      def listen(from:, to:)
        notes = @score.between(from:, to:)
        return if notes.empty?

        lengths = Array.new(OCTAVE, 0.0)
        notes.each do |note|
          accent = note.onset >= from ? @score.bar_at(note.onset).accent(note.onset) : HELD_OVER
          lengths[note.pitch.pitch_class] += note.overlap(from:, to:).to_f * accent
        end

        first = notes.select { |note| note.onset <= from }.min_by(&:midi) ||
          notes.min_by { |note| [note.onset, note.midi] }
        Sound.new(
          all: shares(lengths),
          bass: shares(bass_lengths(notes, from:, to:)),
          first_bass: T.must(first).pitch.pitch_class,
          scale: Theory::Key.new(tonic: @score.bar_at(from).fifths, mode: :major).scale
        )
      end

      # How long each pitch class is the lowest note sounding.
      T::Sig::WithoutRuntime.sig {
        params(notes: T::Array[Scores::Note], from: Rational, to: Rational).returns(T::Array[Float])
      }
      def bass_lengths(notes, from:, to:)
        lengths = Array.new(OCTAVE, 0.0)
        times = notes
          .flat_map { |note| [note.onset, note.finish] }
          .push(from, to)
          .uniq
          .select { |time| time.between?(from, to) }
          .sort
        Common::Neighbors.in(times).each do |start, stop|
          low = notes.select { |note| note.sounding_at?(start) }.min_by(&:midi)
          lengths[low.pitch.pitch_class] += (stop - start).to_f if low
        end

        lengths
      end

      T::Sig::WithoutRuntime.sig { params(lengths: T::Array[Float]).returns(T::Array[Float]) }
      def shares(lengths)
        total = lengths.sum
        total.zero? ? lengths : lengths.map { |length| length / total }
      end

      # The best way to cut a bar at its beats: each piece scores its fit times its
      # length, and each cut costs @change_cost.
      T::Sig::WithoutRuntime.sig { params(bar: Scores::Bar).returns(T::Array[Harmony]) }
      def split(bar)
        beats = (bar.length / bar.beat_length).floor
        cuts = [*(0..beats).map { |beat| bar.start + beat * bar.beat_length }, bar.finish].uniq
        best = T.let(
          {bar.start => [0.0, []]},
          T::Hash[Rational, [Float, T::Array[[Rational, Rational]]]]
        )
        cuts.drop(1).each do |stop|
          options = cuts.take_while { |start| start < stop }.map do |start|
            total, pieces = best.fetch(start)
            [total + worth(bar, from: start, to: stop), pieces + [[start, stop]]]
          end

          best[stop] = T.must(options.max_by(&:first))
        end

        best.fetch(bar.finish).last.filter_map { |from, to| between(from:, to:) }
      end

      # What one piece of a bar adds to the score.
      T::Sig::WithoutRuntime.sig { params(bar: Scores::Bar, from: Rational, to: Rational).returns(Float) }
      def worth(bar, from:, to:)
        fit = rank(from:, to:).first&.fit || 0.0
        fit * ((to - from) / bar.beat_length).to_f - (from == bar.start ? 0 : @change_cost)
      end

      # Neighboring stretches with the same chord become one.
      T::Sig::WithoutRuntime.sig { params(found: T::Array[Harmony]).returns(T::Array[Harmony]) }
      def join_repeats(found)
        found
          .slice_when { |one, following| one.chord != following.chord || one.bar != following.bar }
          .filter_map do |same|
            same.one? ? same.first : between(from: same.first.onset, to: same.last.finish)
          end
      end

      # Spells a template for the key, over the bass note that sounds.
      T::Sig::WithoutRuntime.sig {
        params(template: Template, bar: Scores::Bar, from: Rational).returns(Theory::Chord)
      }
      def name(template, bar:, from:)
        chord = Theory::Chord.build(
          root: Theory::Fifths.nearest(template.root_pc, signature: bar.fifths),
          quality: template.quality
        )
        low = @score.at(from).min_by(&:midi)
        low && chord.include?(low.pitch.pitch_class) ? chord.over(low.pitch.pitch_class) : chord
      end

      T::Sig::WithoutRuntime.sig {
        params(chord: Theory::Chord, from: Rational, to: Rational).returns(T::Array[Embellishment])
      }
      def embellishments(chord, from:, to:)
        strangers = @score.between(from:, to:).reject { |note|
          chord.include?(note.pitch.pitch_class)
        }
        strangers.map { |note| Embellishment.new(note:, kind: kind_of(note, from:)) }
      end

      # Names a note outside the chord by how its own voice enters and leaves it.
      T::Sig::WithoutRuntime.sig { params(note: Scores::Note, from: Rational).returns(Symbol) }
      def kind_of(note, from:)
        line = @voices.fetch([note.part, note.staff, note.voice])
        place = T.must(line.index(note))
        before = line[place - 1] if place.positive?
        after = line[place + 1]
        into = note.midi - before.midi if before
        out = after.midi - note.midi if after

        prepared = note.onset < from || into == 0
        return :suspension if prepared && [-1, -2].include?(out)
        return :anticipation if out == 0

        into && out ? kind_of_move(into, out) : :other
      end

      # into and out are how far the line moves to reach the note, and to leave it.
      T::Sig::WithoutRuntime.sig { params(into: Integer, out: Integer).returns(Symbol) }
      def kind_of_move(into, out)
        case [step?(into), step?(out)]
        when [true, true]
          into.positive? == out.positive? ? :passing : :neighbor
        when [false, true]
          :appoggiatura
        when [true, false]
          :escape
        else
          :other
        end
      end

      # A semitone or a whole tone, either way.
      T::Sig::WithoutRuntime.sig { params(semitones: Integer).returns(T::Boolean) }
      def step?(semitones) = semitones.abs.between?(1, 2)

      # The top note of each chord stands for its voice, which is enough to tell a step from a leap.
      T::Sig::WithoutRuntime.sig { returns(T::Hash[T::Array[String], T::Array[Scores::Note]]) }
      def voices
        @score
          .notes
          .group_by { |note| [note.part, note.staff, note.voice] }
          .transform_values { |notes| notes.sort_by { |note| [note.onset, note.midi] } }
      end
    end
  end
end
