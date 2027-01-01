# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Piano
      # Some pitches to strike together, and what they cost the music.
      class Voicing < T::Struct
        const :pitches, T::Array[Integer]
        const :cost, Float
      end

      # What could be played at one moment. bell is a bass note that rings on.
      class Moment < T::Struct
        const :tick, Integer
        const :section, Section
        const :tune, T.nilable(Integer)
        const :bell, T.nilable(Integer)
        const :voicings, T::Array[Voicing]
      end

      # Lists the ways to play each moment of a piano score. The tune is in all of them.
      # The rest can be thinned, at a price, so that the hand has something to choose from.
      class Voicer
        extend T::Sig

        # What a chord loses.

        # For each note name that is gone.
        MISSING = 3.0
        DOUBLED = 0.4

        # For each note short of the most a chord may have.
        THINNER = 1.2
        THINNER_WHEN_FULL = 4.0

        # For each semitone inside it, and for each close interval low down.
        GRINDING = 4.0
        MUDDY = 1.5
        CLEAR_ABOVE = 53
        CLEAR_INTERVAL = 4

        # What broken chords lose.
        WITHOUT_BASS = 8.0
        BASS_MOVED = 4.0
        WITHOUT_INNER = 3.0

        # A toccata has the same chord again a moment later.
        WITHOUT_INNER_IN_TOCCATA = 1.5

        # How far below the tune a chord may reach, in semitones.
        WIDEST = 19
        WIDEST_WHEN_FULL = 33

        # Octaves of one note, struck below this, are a bell.
        BELL_BELOW = 48

        # A left hand this high moves with the tune when that goes down.
        HIGH_LEFT = Guitar::OPEN_D

        # How many octaves a loud bell may have, and what each one it lacks costs.
        BELL_OCTAVES = 3
        WEAKER_BELL = 30.0

        # The best ways to voice one chord that are worth trying.
        MOST_VOICINGS = 40

        T::Sig::WithoutRuntime.sig { params(tuning: T::Array[Integer], transpose: Integer).void }
        def initialize(tuning:, transpose:)
          @tuning = tuning
          @transpose = transpose
          @lowest = T.let(T.must(tuning.first), Integer)
        end

        # above is what the right hand strikes, and below the left. on_beat says whether a
        # beat starts here. A chord that is only a bell turns into a single bass.
        T::Sig::WithoutRuntime.sig do
          params(
            tick: Integer,
            above: T::Array[Integer],
            below: T::Array[Integer],
            section: Section,
            on_beat: T::Boolean,
            bell: T::Boolean
          )
            .returns(Moment)
        end
        def moment(tick, above:, below:, section:, on_beat:, bell: false)
          if section.texture != "chords"
            broken_chord(tick, above:, below:, section:, on_beat:)
          elsif bell || above.empty? || bell?(above + below)
            low = T.must((below + above).min)
            only_bell(tick, pitch: raised(low + @transpose), section:)
          else
            chord(tick, above:, below:, section:)
          end
        end

        private

        # Up by octaves until the guitar can reach it.
        T::Sig::WithoutRuntime.sig { params(pitch: Integer).returns(Integer) }
        def raised(pitch)
          pitch += OCTAVE while pitch < @lowest
          pitch
        end

        T::Sig::WithoutRuntime.sig { params(pitches: T::Array[Integer]).returns(T::Array[Integer]) }
        def names_of(pitches) = pitches.map { |pitch| pitch % OCTAVE }

        T::Sig::WithoutRuntime.sig { params(pitches: T::Array[Integer]).returns(T::Boolean) }
        def bell?(pitches) = names_of(pitches).uniq.one? && T.must(pitches.min) < BELL_BELOW

        # A loud bell is struck in as many octaves as the hand can reach. A quiet one is a
        # single note.
        T::Sig::WithoutRuntime.sig { params(tick: Integer, pitch: Integer, section: Section).returns(Moment) }
        def only_bell(tick, pitch:, section:)
          most = section.full ? BELL_OCTAVES : 1
          voicings = (1..most).map do |count|
            pitches = Array.new(count) { |octave| pitch + OCTAVE * octave }
            Voicing.new(pitches:, cost: WEAKER_BELL * (most - count))
          end

          Moment.new(tick:, section:, bell: pitch, voicings:)
        end

        # A low octave under a chord is a bell as well.
        T::Sig::WithoutRuntime.sig do
          params(
            tick: Integer,
            above: T::Array[Integer],
            below: T::Array[Integer],
            section: Section
          )
            .returns(Moment)
        end
        def chord(tick, above:, below:, section:)
          tune = T.must(above.max) + @transpose + OCTAVE * section.octave
          low, high = below.partition { |pitch| pitch < @lowest }
          names = names_of((above + high).map { |pitch| pitch + @transpose }).uniq
          voicings = chords_under(tune, names:, section:)
          bell = raised(T.must(low.min) + @transpose) if low.any?
          voicings = voicings.flat_map { |voicing| with_bell(voicing, bell:) } if bell
          Moment.new(tick:, section:, tune:, bell:, voicings:)
        end

        # The chord over its bell, or without it. The chord may have that note already.
        T::Sig::WithoutRuntime.sig { params(voicing: Voicing, bell: Integer).returns(T::Array[Voicing]) }
        def with_bell(voicing, bell:)
          [
            Voicing.new(pitches: [bell, *voicing.pitches].uniq, cost: voicing.cost),
            Voicing.new(pitches: voicing.pitches, cost: voicing.cost + WITHOUT_BASS)
          ]
        end

        # Notes with these names, close under the tune.
        T::Sig::WithoutRuntime.sig do
          params(tune: Integer, names: T::Array[Integer], section: Section)
            .returns(T::Array[Voicing])
        end
        def chords_under(tune, names:, section:)
          lowest = [tune - (section.full ? WIDEST_WHEN_FULL : WIDEST), Guitar::OPEN_A].max
          places = (lowest..tune - 2).select { |pitch| names.include?(pitch % OCTAVE) }
          under = (1...section.notes).flat_map { |count| places.combination(count).to_a }
          under = [[]] if under.empty?
          found = under.map { |inner| voicing([*inner, tune], names:, section:) }
          # Between equals, higher notes are clearer.
          found
            .sort_by { |voicing| [voicing.cost, voicing.pitches.map(&:-@)] }
            .first(MOST_VOICINGS)
        end

        T::Sig::WithoutRuntime.sig do
          params(pitches: T::Array[Integer], names: T::Array[Integer], section: Section)
            .returns(Voicing)
        end
        def voicing(pitches, names:, section:)
          present = names_of(pitches)
          gone = section.full ? THINNER_WHEN_FULL : THINNER
          cost = MISSING * (names - present).size
          cost += DOUBLED * (present.size - present.uniq.size)
          cost += gone * (section.notes - pitches.size)
          Voicing.new(pitches:, cost: cost + roughness(pitches))
        end

        T::Sig::WithoutRuntime.sig { params(pitches: T::Array[Integer]).returns(Float) }
        def roughness(pitches)
          pairs = Common::Neighbors.in(pitches)
          grinding = pairs.count { |low, high| high - low == SEMITONE }
          muddy = pairs.count { |low, high| low < CLEAR_ABOVE && high - low < CLEAR_INTERVAL }
          GRINDING * grinding + MUDDY * muddy
        end

        # The top note on the beat is the tune. The others are there to be thinned.
        T::Sig::WithoutRuntime.sig do
          params(
            tick: Integer,
            above: T::Array[Integer],
            below: T::Array[Integer],
            section: Section,
            on_beat: T::Boolean
          )
            .returns(Moment)
        end
        def broken_chord(tick, above:, below:, section:, on_beat:)
          top = above.map { |pitch| pitch + @transpose + OCTAVE * section.octave }
          tune = top.max if on_beat || section.texture == "toccata"
          inner = (top - [tune]).map { |pitch| raised(pitch) }.uniq
          line = below.map { |pitch| left_note(pitch, section:) }.sort
          voicings = basses(line).flat_map { |bass, cost|
            over_bass(bass, inner:, tune:, section:).map { |voicing|
              Voicing.new(pitches: voicing.pitches, cost: voicing.cost + cost)
            }
          }
          Moment.new(tick:, section:, tune:, bell: line.find { |low| low == @lowest }, voicings:)
        end

        T::Sig::WithoutRuntime.sig { params(pitch: Integer, section: Section).returns(Integer) }
        def left_note(pitch, section:)
          follows = section.octave.negative? && pitch >= HIGH_LEFT
          raised(pitch + @transpose + (follows ? OCTAVE * section.octave : 0))
        end

        # Ways to play the left hand's notes, and what each costs: the top or the bottom one,
        # all of them, the bottom one in another octave, or nothing.
        T::Sig::WithoutRuntime.sig { params(line: T::Array[Integer]).returns(T::Array[[T::Array[Integer], Float]]) }
        def basses(line)
          return [[[], 0.0]] if line.empty?

          low = T.must(line.first)
          moved = [low - OCTAVE, low + OCTAVE].select { |pitch| pitch >= @lowest } - line
          [
            *[line.last(1), line.first(1), line].uniq.map { |bass| [bass, 0.0] },
            [[], WITHOUT_BASS],
            *moved.map { |pitch| [[pitch], BASS_MOVED] }
          ]
        end

        # A bass with some or all of the inner notes, and the tune on top.
        T::Sig::WithoutRuntime.sig do
          params(
            bass: T::Array[Integer],
            inner: T::Array[Integer],
            tune: T.nilable(Integer),
            section: Section
          )
            .returns(T::Array[Voicing])
        end
        def over_bass(bass, inner:, tune:, section:)
          price = section.texture == "toccata" ? WITHOUT_INNER_IN_TOCCATA : WITHOUT_INNER
          kept = (0..inner.size).flat_map { |count| inner.combination(count).to_a }
          kept.filter_map do |notes|
            pitches = [*bass, *notes, tune].compact.uniq.sort
            next if pitches.empty? || pitches.size > section.notes + 1
            next if tune && pitches.last != tune

            Voicing.new(pitches:, cost: price * (inner.size - notes.size))
          end
        end
      end
    end
  end
end
