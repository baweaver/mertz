# typed: strict
# frozen_string_literal: true

module Mertz
  module Tabs
    # How loud a guitarist plays each note: the tune over its accompaniment, the first beat a little more than the
    # others, and as the score says. Loudness is a share of what the string can do, so half is 6 decibels less.
    class Performance
      extend T::Sig

      # Next to the tune. 22 pianists struck the inner voices of two pieces of Chopin 13 to 24 MIDI velocities softer than
      # the tune, or 18 on average, which their piano made 8 decibels. Goebl shows that in figure 6. This is 7, since a
      # guitar has fewer notes to hide behind.
      # https://doi.org/10.1121/1.1376133
      INNER = 0.45

      # Between the two. Those pianists played the bass no louder than the inner voices, but a guitar's bass carries the
      # harmony on one string, so this is a matter of taste.
      BASS = 0.67

      # The highest note that can be a bass: the open third string.
      HIGHEST_BASS = 55

      # A note that the left hand slurs, next to a plucked one. It is a matter of taste.
      SLURRED = 0.7

      # Next to the first beat of a measure. Drake and Palmer found that pianists bring out the meter. How much louder that
      # makes the strong beats is a matter of taste.
      # https://doi.org/10.2307/40285574
      BEAT_SHARE = 0.93
      BETWEEN = 0.87

      # Each loudness from the softest dynamic, as a share.
      LEVELS = T.let(Engraver::LOUDNESS.values.map { |percent| percent / 100.0 }.freeze, T::Array[Float])

      # The same as MIDI has it.
      VELOCITIES = T.let(Songs::Dynamics::USUAL.values.map(&:to_f).freeze, T::Array[Float])

      # tune says whether it can have one. The second guitar of a duet has none.
      T::Sig::WithoutRuntime.sig { params(tab: Tab, tune: T::Boolean).void }
      def initialize(tab, tune: true)
        @tab = tab
        @drones = T.let(Voices::Drones.of(tab), T::Set[Strike])
        @tune = T.let(tune ? tune_of(tab) : {}, T::Hash[Integer, Integer])
        @basses = T.let(basses_of(tab), T::Set[Strike])
        @loudness = T.let(loudness_of(tab), Songs::Loudness)
      end

      # How far the string swings.
      T::Sig::WithoutRuntime.sig { params(tick: Integer, pitch: Integer).returns(Float) }
      def loudness(tick, pitch:) = between(LEVELS, place: @loudness.at(tick)) * share(tick, pitch:)

      # The same for MIDI. Synthesizers take a velocity for the square root of a loudness.
      # https://www.cs.cmu.edu/~rbd/papers/velocity-icmc2006.pdf
      T::Sig::WithoutRuntime.sig { params(tick: Integer, pitch: Integer).returns(Integer) }
      def velocity(tick, pitch:)
        [(between(VELOCITIES, place: @loudness.at(tick)) * Math.sqrt(share(tick, pitch:))).round, 1].max
      end

      private

      # Next to a note of the tune on the first beat, which has 1. Whatever makes a single note softer goes here.
      T::Sig::WithoutRuntime.sig { params(tick: Integer, pitch: Integer).returns(Float) }
      def share(tick, pitch:)
        part(tick, pitch:) * stress(tick) * (@tab.slurs.key?([tick, pitch]) ? SLURRED : 1.0)
      end

      T::Sig::WithoutRuntime.sig { params(tick: Integer, pitch: Integer).returns(Float) }
      def part(tick, pitch:)
        return 1.0 if @tune[tick] == pitch

        (@basses.include?([tick, pitch]) ? BASS : INNER) *
          (@drones.include?([tick, pitch]) ? Voices::Drones::QUIETER : 1.0)
      end

      # A pickup has no first beat, and is counted from its end.
      T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(Float) }
      def stress(tick)
        measure = @tab.measure_at(tick)
        return 1.0 if tick == measure.start && measure.number.positive?

        ((measure.stop - tick) % measure.beat).zero? ? BEAT_SHARE : BETWEEN
      end

      # Between two dynamics, as far as the place is.
      T::Sig::WithoutRuntime.sig { params(values: T::Array[Float], place: Float).returns(Float) }
      def between(values, place:)
        low = values.fetch(place.floor)
        low + (values.fetch(place.ceil) - low) * (place % 1)
      end

      # Tick => pitch. Where nobody knows the tune, it is the highest note that nothing higher sounds over. So it is
      # where the tune says nothing for a measure or more, as before a singer comes in.
      T::Sig::WithoutRuntime.sig { params(tab: Tab).returns(T::Hash[Integer, Integer]) }
      def tune_of(tab)
        lead = tab.markings.lead
        silences = silences_in(tab)
        highest = outermost(tab) { |pitch, other| other > pitch }
        highest.select { |tick, _| silences.any? { |silence| silence.cover?(tick) } }.to_h.merge(lead)
      end

      # Where the tune neither sounds nor comes back within a measure. Before it starts and after it ends any time counts.
      T::Sig::WithoutRuntime.sig { params(tab: Tab).returns(T::Array[T::Range[Integer]]) }
      def silences_in(tab)
        sung = tab.steps.filter_map { |step|
          pitch = tab.markings.lead[step.tick]
          [step.tick, step.ends.fetch(pitch, step.tick)] if pitch
        }
        opening, finish = T.must(tab.measures.first).start, T.must(tab.measures.last).stop
        gaps = [[opening, opening], *sung, [finish, finish]].each_cons(2).map { |one, other|
          T.must(one).last...T.must(other).first
        }
        inner = T.must(gaps[1...-1]).select { |gap| gap.end - gap.begin >= tab.measure_at(gap.begin).length }
        [T.must(gaps.first), *inner, T.must(gaps.last)].uniq
      end

      # The lowest notes that nothing lower sounds under.
      T::Sig::WithoutRuntime.sig { params(tab: Tab).returns(T::Set[Strike]) }
      def basses_of(tab)
        outermost(tab) { |pitch, other| other < pitch }.select { |_, pitch| pitch < HIGHEST_BASS }.to_set
      end

      # At each onset the note that no other is beyond, of those struck with it and those that still sound.
      T::Sig::WithoutRuntime.sig {
        params(tab: Tab, beyond: T.proc.params(pitch: Integer, other: Integer).returns(T::Boolean))
          .returns(T::Array[Strike])
      }
      def outermost(tab, &beyond)
        sounding = T.let({}, T::Hash[Integer, Integer])
        tab.steps.filter_map do |step|
          sounding.select! { |_, stop| stop > step.tick }
          sounding.merge!(step.ends)
          found = step.ends.keys.find { |pitch| sounding.keys.none? { |other| beyond.call(pitch, other) } }
          [step.tick, found] if found
        end
      end

      T::Sig::WithoutRuntime.sig { params(tab: Tab).returns(Songs::Loudness) }
      def loudness_of(tab)
        marks = tab.markings
        Songs::Loudness.new(marks.dynamics, measures: tab.measures, hairpins: marks.hairpins, words: marks.words)
      end
    end
  end
end
