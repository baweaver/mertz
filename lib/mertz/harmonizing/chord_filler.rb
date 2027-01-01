# typed: strict
# frozen_string_literal: true

module Mertz
  module Harmonizing
    # Inner notes chosen for one stretch of harmony.
    class Filling < T::Struct
      extend T::Sig

      BEAT_DIGITS = 2

      const :harmony, Harmony
      const :places, T::Array[Guitar::Place]
      const :missing, T::Array[Symbol]
      const :cost, Float

      T::Sig::WithoutRuntime.sig { returns(T::Array[Theory::Pitch]) }
      def pitches
        places.map { |midi, _, _| harmony.chord.spell(midi, signature: harmony.bar.fifths) }
      end

      T::Sig::WithoutRuntime.sig { returns(String) }
      def to_s
        added = pitches.empty? ? "nothing" : pitches.join(" ")
        "bar #{harmony.bar.number}, beat " \
          "#{harmony.beat.to_f.round(BEAT_DIGITS)}: #{harmony.chord} add #{added}"
      end
    end

    # Fills the space between a melody and a bass with chord tones a hand can reach.
    #
    # For each harmony it lists the inner notes that fit under every melody note and
    # over every bass note while the chord lasts, keeps those the left hand can hold
    # throughout, then picks the sequence whose inner voices move least.
    class ChordFiller
      extend T::Sig

      RHYTHMS = T.let(%i[block beats offbeats broken].freeze, T::Array[Symbol])

      # How many may sound together, with the melody and the bass.
      MOST_NOTES = 4

      # Sets of inner notes to consider for each chord.
      CANDIDATES = 14

      # Places on the neck to try for each set.
      WAYS_TO_HOLD = 6

      # Semitones to leave above the lowest string when no bass sounds.
      ROOM_FOR_BASS = 4

      # What it costs to leave a chord tone out.
      MISSING = T.let(
        {third: 1.6, fourth: 1.6, seventh: 0.8, ninth: 0.8, root: 0.5, fifth: 0.2}.freeze,
        T::Hash[Symbol, Float]
      )

      # Times what the hand has to do.
      EFFORT = 0.6

      # A second third or seventh, which sticks out.
      DOUBLED_TENDENCY = 0.4

      # Notes less than CLOSE apart below LOW, which blur.
      CROWDED_BASS = 0.6
      CLOSE = 5
      LOW = 48

      # Adding fewer than two notes.
      THIN = T.let({0 => 0.9, 1 => 0.25}.freeze, T::Hash[Integer, Float])

      # For each semitone an inner voice moves.
      MOVEMENT = 0.08

      # Chords you name yourself, one entry for each bar: ["G", "D7 G", "C"].
      T::Sig::WithoutRuntime.sig { params(names: T::Array[String], score: Scores::Score).returns(T::Array[Harmony]) }
      def self.harmonies_from(names, score:)
        score.bars.zip(names).flat_map do |bar, entry|
          chords = entry.to_s.split
          chords.each_with_index.map do |name, index|
            duration = bar.length / chords.size
            Harmony.new(
              bar:,
              onset: bar.start + duration * index,
              duration:,
              chord: Theory::Chord.parse(name)
            )
          end
        end
      end

      T::Sig::WithoutRuntime.sig do
        params(
          score: Scores::Score,
          fretboard: Guitar::Fretboard,
          harmonies: T.nilable(T::Array[Harmony]),
          voices: Integer
        )
          .void
      end
      def initialize(score, fretboard: Guitar::Fretboard.new, harmonies: nil, voices: 2)
        @score = score
        @fretboard = fretboard
        @voices = voices
        @harmonies = T.let(harmonies || ChordFinder.new(score).changes, T::Array[Harmony])
        @fillings = T.let(nil, T.nilable(T::Array[Filling]))
      end

      T::Sig::WithoutRuntime.sig { returns(T::Array[Filling]) }
      def fillings
        @fillings ||= Common::CheapestPath
          .find(@harmonies.map { |harmony| candidates(harmony) }) do |path, filling|
            filling.cost + motion(path.last, to: filling)
          end
          .last
      end

      # The fillings as notes in one of the RHYTHMS.
      T::Sig::WithoutRuntime.sig { params(rhythm: Symbol).returns(T::Array[Scores::AddedNote]) }
      def notes(rhythm: :block)
        raise Error, "Rhythm must be one of: #{RHYTHMS.join(", ")}" unless RHYTHMS.include?(rhythm)

        fillings.reject { |filling| filling.places.empty? }.flat_map do |filling|
          case rhythm
          when :beats
            beats(filling)
          when :offbeats
            offbeats(filling)
          when :broken
            broken(filling)
          else
            block(filling)
          end
        end
      end

      # Writes the score with the new notes to a MusicXML file.
      T::Sig::WithoutRuntime.sig { params(path: String, rhythm: Symbol, symbols: T::Boolean).void }
      def write(path, rhythm: :block, symbols: true)
        Scores::Writer.new(@score).write(path, notes: notes(rhythm:), symbols: symbols ? @harmonies : [])
      end

      private

      T::Sig::WithoutRuntime.sig { params(harmony: Harmony).returns(T::Array[Filling]) }
      def candidates(harmony)
        times = [*@score.onsets(from: harmony.onset, to: harmony.finish), harmony.onset].uniq
        sonorities = times.map { |time| @score.at(time).map(&:midi).uniq }.reject(&:empty?)
        nothing = rate([], harmony:, sonorities:, effort: 0.0)
        busiest = sonorities.map(&:size).max || MOST_NOTES
        return [nothing] if busiest >= MOST_NOTES

        room = [@voices, MOST_NOTES - busiest].min
        sets = (1..room).flat_map { |size| inner_notes(harmony, sonorities:).combination(size).to_a }
        sets
          .filter_map { |set|
            hold(set, harmony:, sonorities:)
          }
          .min_by(CANDIDATES, &:cost) +
          [nothing]
      end

      # Chord tones above every bass note and below every melody note.
      T::Sig::WithoutRuntime.sig do
        params(
          harmony: Harmony,
          sonorities: T::Array[T::Array[Integer]]
        )
          .returns(T::Array[Integer])
      end
      def inner_notes(harmony, sonorities:)
        without_bass = @fretboard.range.begin + ROOM_FOR_BASS
        low = T.must(sonorities.map { |midis| midis.one? ? without_bass : T.must(midis.min) }.max)
        high = T.must(sonorities.map { |midis| T.must(midis.max) }.min)
        ((low + 1)...high).select { |midi|
          harmony.chord.include?(midi % OCTAVE)
        } -
          sonorities.flatten
      end

      # The easiest single place to leave these inner notes while everything else moves.
      T::Sig::WithoutRuntime.sig do
        params(
          set: T::Array[Integer],
          harmony: Harmony,
          sonorities: T::Array[T::Array[Integer]]
        )
          .returns(
            T.nilable(Filling)
          )
      end
      def hold(set, harmony:, sonorities:)
        shapes = @fretboard.grips(T.must(sonorities.first) | set)
        ways = shapes
          .map { |shape| shape.places.select { |midi, _, _| set.include?(midi) } }
          .uniq
          .first(WAYS_TO_HOLD)
        fillings = ways.filter_map do |places|
          fixed = places.to_h { |midi, string, fret| [midi, [string, fret]] }
          grips = sonorities.filter_map { |midis| @fretboard.grips(midis | set, fixed:).first }
          if grips.size == sonorities.size
            rate(places, harmony:, sonorities:, effort: grips.sum(0.0, &:cost) / grips.size)
          end
        end

        fillings.min_by(&:cost)
      end

      T::Sig::WithoutRuntime.sig do
        params(
          places: T::Array[Guitar::Place],
          harmony: Harmony,
          sonorities: T::Array[T::Array[Integer]],
          effort: Float
        )
          .returns(
            Filling
          )
      end
      def rate(places, harmony:, sonorities:, effort:)
        midis = places.map(&:first)
        names = midis.map { |midi| midi % OCTAVE }
        present = sonorities.flatten.map { |midi| midi % OCTAVE }
        missing = harmony.chord.tones.reject { |tone| (present + names).include?(tone.pitch_class) }
        doubled = names.select { |name| present.include?(name) }
        cost = EFFORT * effort + missing.sum { |tone| MISSING.fetch(tone.role) }
        cost += DOUBLED_TENDENCY *
          tendencies(doubled, chord: harmony.chord) +
          CROWDED_BASS *
          crowded((sonorities.first || []) | midis) +
          THIN.fetch(midis.size, 0.0)
        Filling.new(harmony:, places:, missing: missing.map(&:role), cost:)
      end

      # How many of these notes want to move somewhere.
      T::Sig::WithoutRuntime.sig { params(pitch_classes: T::Array[Integer], chord: Theory::Chord).returns(Integer) }
      def tendencies(pitch_classes, chord:)
        pitch_classes.count { |pitch_class| chord.tone(pitch_class)&.essential? }
      end

      # How many low intervals are close enough to blur.
      T::Sig::WithoutRuntime.sig { params(midis: T::Array[Integer]).returns(Integer) }
      def crowded(midis)
        Common::Neighbors.in(midis.sort).count { |low, high| low < LOW && high - low < CLOSE }
      end

      T::Sig::WithoutRuntime.sig { params(before: T.nilable(Filling), to: Filling).returns(Float) }
      def motion(before, to:)
        return 0.0 if before.nil? || before.places.empty? || to.places.empty?

        MOVEMENT * Theory::VoiceLeading.distance(from: before.places.map(&:first), to: to.places.map(&:first))
      end

      # --- rhythms -----------------------------------------------------------------

      T::Sig::WithoutRuntime.sig { params(filling: Filling).returns(T::Array[Scores::AddedNote]) }
      def block(filling)
        strike(filling, from: filling.harmony.onset, duration: filling.harmony.duration)
      end

      T::Sig::WithoutRuntime.sig { params(filling: Filling).returns(T::Array[Scores::AddedNote]) }
      def beats(filling)
        pulses(filling, length: filling.harmony.bar.beat_length).flat_map { |from, duration|
          strike(filling, from:, duration:)
        }
      end

      # Leaves the first beat to the bass, the way a waltz or minuet is accompanied.
      T::Sig::WithoutRuntime.sig { params(filling: Filling).returns(T::Array[Scores::AddedNote]) }
      def offbeats(filling)
        _bass, *rest = pulses(filling, length: filling.harmony.bar.beat_length)
        return block(filling) if rest.empty?

        rest.flat_map { |from, duration| strike(filling, from:, duration:) }
      end

      # One inner note at a time, in half beats, starting after the bass.
      T::Sig::WithoutRuntime.sig { params(filling: Filling).returns(T::Array[Scores::AddedNote]) }
      def broken(filling)
        _bass, *rest = pulses(filling, length: filling.harmony.bar.beat_length / 2)
        return block(filling) if rest.empty?

        pitches = filling.pitches.sort
        rest.each_with_index.flat_map { |(from, duration), index|
          strike(filling, from:, duration:, pitches: [T.must(pitches[index % pitches.size])])
        }
      end

      T::Sig::WithoutRuntime.sig do
        params(
          filling: Filling,
          from: Rational,
          duration: Rational,
          pitches: T::Array[Theory::Pitch]
        )
          .returns(
            T::Array[Scores::AddedNote]
          )
      end
      def strike(filling, from:, duration:, pitches: filling.pitches)
        bar = filling.harmony.bar
        pitches.map { |pitch| Scores::AddedNote.new(pitch:, bar:, offset: from - bar.start, duration:) }
      end

      # Cuts a harmony into even pulses: the start and length of each.
      T::Sig::WithoutRuntime.sig { params(filling: Filling, length: Rational).returns(T::Array[[Rational, Rational]]) }
      def pulses(filling, length:)
        harmony = filling.harmony
        count = (harmony.duration / length).ceil
        Array.new(count) do |index|
          from = harmony.onset + index * length
          [from, [length, harmony.finish - from].min]
        end
      end
    end
  end
end
