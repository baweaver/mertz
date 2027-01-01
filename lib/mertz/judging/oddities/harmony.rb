# typed: strict
# frozen_string_literal: true

module Mertz
  module Judging
    class Oddities
      # Notes that don't belong, and chords too low and close to be clear.
      class Harmony < Search
        # What makes a note a stranger: being outside the key, rubbing against another, coming
        # once, and not being in the recording. Leading by step to the next note excuses it.
        OUTSIDE = 0.45
        IN_KEY = 0.1
        CLASH = 0.25
        ONCE = 0.15
        TWICE = -0.2
        PASSING = -0.4
        UNHEARD = 0.35
        HEARD = -0.45

        # The share of the music nearby that a note name in its harmony has.
        COMMON = 0.045
        RARER = 3

        # Beats on each side that make up the harmony, and the most a long note counts there.
        REACH = 8
        SHORTEST = 6

        SCALES = T.let(
          {
            [0, 2, 4, 5, 7, 9, 11] => 0.0,
            # Both sixths and sevenths, which a minor key uses freely.
            [0, 2, 3, 5, 7, 8, 9, 10, 11] => -0.035
          }.freeze,
          T::Hash[T::Array[Integer], Float]
        )

        # What the home note and its fifth say about the key.
        HOME = 0.12
        FIFTH = 0.06
        SEMITONES_TO_FIFTH = 7

        # Semitones that rub, and beats for which a note is still in the ear.
        RUBS = T.let([1, 11, 13].freeze, T::Array[Integer])
        RINGING = 4

        # Moments before and after a passing note.
        NEIGHBORS = 3

        # Two notes this low and this close growl.
        MUDDY_BELOW = 50
        MUDDY = 4
        MUD = 0.6

        T::Sig::WithoutRuntime.sig { override.returns(T::Array[Oddity]) }
        def call = strangers + mud

        private

        T::Sig::WithoutRuntime.sig { returns(T::Array[Oddity]) }
        def strangers
          moments.each_with_index.flat_map do |here, index|
            names = names_near(here.tick)
            here.notes.filter_map do |note|
              sure = strangeness(note, index:, names:)
              oddity(:stranger, index, sure:, pitch: note.pitch) if sure&.positive?
            end
          end
        end

        T::Sig::WithoutRuntime.sig do
          params(note: Note, index: Integer, names: T::Array[Float]).returns(T.nilable(Float))
        end
        def strangeness(note, index:, names:)
          share = T.must(names[note.pitch % OCTAVE])
          belongs = share > COMMON || scale_of(names).include?(note.pitch % OCTAVE)
          there = witness&.there?(moment(index).tick, pitch: note.pitch)
          # The key can't tell a wrong note that is in it, but the recording can.
          return if belongs && there != false

          (belongs ? IN_KEY : OUTSIDE + (COMMON - share) * RARER) +
            excuses(note, index:) +
            (there.nil? ? 0 : (there ? HEARD : UNHEARD))
        end

        # What the notes around it say for or against it.
        T::Sig::WithoutRuntime.sig { params(note: Note, index: Integer).returns(Float) }
        def excuses(note, index:)
          (clash?(note, index:) ? CLASH : 0.0) +
            (passing?(note, index:) ? PASSING : 0.0) +
            (figure?(note, index:) ? TWICE : ONCE)
        end

        # The share of each note name in the measures around a tick.
        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(T::Array[Float]) }
        def names_near(tick)
          sums = Array.new(OCTAVE, 0.0)
          first = moments.bsearch_index { |one| one.tick >= tick - REACH * BEAT } || 0
          T.must(moments[first..]).each do |one|
            break if one.tick > tick + REACH * BEAT

            one.notes.each { |note| sums[note.pitch % OCTAVE] += (note.stop - one.tick).clamp(SHORTEST, BEAT) }
          end

          total = sums.sum
          sums.map { |sum| sum / total }
        end

        # The scale that has the most of what sounds.
        T::Sig::WithoutRuntime.sig { params(names: T::Array[Float]).returns(T::Array[Integer]) }
        def scale_of(names)
          @scales ||= T.let({}, T.nilable(T::Hash[T::Array[Float], T::Array[Integer]]))
          @scales[names] ||= begin
            tried = (0...OCTAVE).flat_map { |home| SCALES.map { |steps, worth| fit(names, home:, steps:, worth:) } }
            T.must(tried.max_by(&:first)).last
          end
        end

        T::Sig::WithoutRuntime.sig do
          params(names: T::Array[Float], home: Integer, steps: T::Array[Integer], worth: Float)
            .returns([Float, T::Array[Integer]])
        end
        def fit(names, home:, steps:, worth:)
          scale = steps.map { |step| (home + step) % OCTAVE }
          fifth = T.must(names[(home + SEMITONES_TO_FIFTH) % OCTAVE])
          [scale.sum(0.0) { |name| T.must(names[name]) } + HOME * T.must(names[home]) + FIFTH * fifth + worth, scale]
        end

        # Whether it is a semitone from something that still sounds.
        T::Sig::WithoutRuntime.sig { params(note: Note, index: Integer).returns(T::Boolean) }
        def clash?(note, index:)
          tick = moment(index).tick
          near = T.must(moments[0..index]).reverse.take_while { |one| one.tick > tick - RINGING * BEAT }
          near.any? { |one|
            one.notes.any? { |other| other.stop > tick && RUBS.include?((other.pitch - note.pitch).abs) }
          }
        end

        # By a tone or a semitone from one note and by a semitone to another.
        T::Sig::WithoutRuntime.sig { params(note: Note, index: Integer).returns(T::Boolean) }
        def passing?(note, index:)
          before = T.must(moments[[index - NEIGHBORS, 0].max...index])
          after = moments[index + 1, NEIGHBORS] || []
          far = -> (near) { near.flat_map(&:notes).map { |other| (other.pitch - note.pitch).abs } }
          far.call(before).any? { |by| by.between?(1, 2) } && far.call(after).include?(1)
        end

        # Whether the same note follows the same note anywhere else.
        T::Sig::WithoutRuntime.sig { params(note: Note, index: Integer).returns(T::Boolean) }
        def figure?(note, index:)
          return false if index.zero?

          moment(index - 1).notes.any? { |before| figures.fetch([before.pitch, note.pitch], 0) > 1 }
        end

        T::Sig::WithoutRuntime.sig { returns(T::Hash[[Integer, Integer], Integer]) }
        def figures
          @figures ||= T.let(
            moments
              .each_cons(2)
              .flat_map { |one, other|
                T.must(one).notes.map(&:pitch).product(T.must(other).notes.map(&:pitch))
              }
              .tally,
            T.nilable(T::Hash[[Integer, Integer], Integer])
          )
        end

        T::Sig::WithoutRuntime.sig { returns(T::Array[Oddity]) }
        def mud
          muddy = moments.map { |one|
            low = one.notes.map(&:pitch).select { |pitch| pitch < MUDDY_BELOW }.sort
            low.each_cons(2).any? { |lower, upper| T.must(upper) - T.must(lower) <= MUDDY }
          }
          odd = muddy.each_index.select { |index| muddy[index] && !usual?(muddy, index) }
          odd.map { |index| oddity(:mud, index, sure: MUD) }
        end
      end
    end
  end
end
