# typed: strict
# frozen_string_literal: true

module Mertz
  module Judging
    # A place in a tab that sounds like a mistake.
    class Oddity < T::Struct
      extend T::Sig

      # What each kind is called.
      NAMES = T.let(
        {
          stutter: "a stutter",
          hiccup: "a hiccup",
          burst: "a sudden burst",
          dead_space: "dead space",
          stranger: "an off note",
          mud: "a muddy chord",
          hop: "a hop in the tune",
          lost_tune: "no tune",
          jagged: "a jagged passage",
          # Where a measure comes back, and only this time is different.
          missing: "a missing note",
          extra: "an extra note",
          changed: "a changed note",
          shifted: "a shifted note"
        }.freeze,
        T::Hash[Symbol, String]
      )

      const :kind, Symbol
      const :measure, Integer
      const :last_measure, Integer
      const :tick, Integer
      const :stop, Integer
      const :pitch, T.nilable(Integer)

      # From 0 to 1.
      const :sure, Float

      T::Sig::WithoutRuntime.sig { returns(String) }
      def to_s
        name = " #{Theory::Semitones.note_name(T.must(pitch))}" if pitch
        place = measure == last_measure ? measure.to_s : "#{measure}-#{last_measure}"
        "bar #{place}: #{NAMES.fetch(kind)}#{name}"
      end
    end

    # Finds the places where a tab doesn't sound like itself: stutters, holes, notes that don't
    # belong and passages that don't flow. A song is its own yardstick, so what it does all the
    # time is style, and the same thing once is an accident. Where a whole passage is odd, tabs
    # of 325 pieces are the yardstick instead. Where a measure comes back, the others like it are.
    #
    # A witness, such as the recording that the tab was made from, knows better than either.
    class Oddities
      extend T::Sig

      # How sure to be before saying something.
      SURE = 0.5

      # Kinds that are about one note or chord, which is no accident if it comes back.
      SINGLE = T.let(%i[stutter stranger mud hop].freeze, T::Array[Symbol])

      class Note < T::Struct
        const :pitch, Integer
        const :stop, Integer
        const :tune, T::Boolean
      end

      # Notes that are struck together. seconds is when.
      class Moment < T::Struct
        const :tick, Integer
        const :seconds, Float
        const :measure, Songs::Measure
        const :notes, T::Array[Note]
      end

      Moments = T.type_alias { T::Array[Moment] }

      # What a witness has to answer.
      module Knowing
        extend T::Sig
        extend T::Helpers

        interface!

        sig { abstract.params(tick: Integer, pitch: Integer).returns(T::Boolean) }
        def there?(tick, pitch:)
        end

        sig { abstract.params(from: Integer, to: Integer).returns(Integer) }
        def starts_between(from, to)
        end
      end

      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(Moments) }
      def self.moments(tab)
        tab.steps.map do |step|
          lead = tab.markings.lead[step.tick]
          notes = step.shape.pitches.map { |pitch|
            Note.new(pitch:, stop: step.ends.fetch(pitch), tune: pitch == lead)
          }
          Moment.new(
            tick: step.tick,
            seconds: tab.clock.seconds_at(step.tick),
            measure: tab.measure_at(step.tick),
            notes:
          )
        end
      end

      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, witness: T.nilable(Knowing)).returns(T::Array[Oddity]) }
      def self.in(tab, witness: nil) = new(moments(tab), witness:).call

      T::Sig::WithoutRuntime.sig { params(moments: Moments, witness: T.nilable(Knowing)).void }
      def initialize(moments, witness: nil)
        @moments = moments
        @witness = witness
      end

      # In the order they are played.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Oddity]) }
      def call
        found = [Rhythm, Harmony, Tune, Flow].flat_map { |kind| kind.new(@moments, witness: @witness).call }
        found.select! { |oddity| oddity.sure >= SURE }
        again = Recurrence.new(@moments, witness: @witness)
        found.reject! { |oddity| SINGLE.include?(oddity.kind) && again.vouched?(oddity) }
        [*found, *again.call].sort_by(&:tick)
      end

      # What every search needs.
      class Search
        extend T::Sig
        extend T::Helpers

        abstract!

        # A way of moving that this share of the moments nearby has is style.
        STYLE = 0.12
        NEARBY = 24

        T::Sig::WithoutRuntime.sig { params(moments: Moments, witness: T.nilable(Knowing)).void }
        def initialize(moments, witness: nil)
          @moments = moments
          @witness = witness
        end

        sig { abstract.returns(T::Array[Oddity]) }
        def call
        end

        private

        T::Sig::WithoutRuntime.sig { returns(Moments) }
        attr_reader :moments

        T::Sig::WithoutRuntime.sig { returns(T.nilable(Knowing)) }
        attr_reader :witness

        T::Sig::WithoutRuntime.sig { params(index: Integer).returns(Moment) }
        def moment(index) = T.must(moments[index])

        # From each moment to the next.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Float]) }
        def seconds
          @seconds ||= T.let(
            moments.each_cons(2).map { |one, other| T.must(other).seconds - T.must(one).seconds },
            T.nilable(T::Array[Float])
          )
        end

        # Whether the moments around one do the same.
        T::Sig::WithoutRuntime.sig { params(list: T::Array[T::Boolean], index: Integer).returns(T::Boolean) }
        def usual?(list, index)
          near = T.must(list[[index - NEARBY, 0].max..index + NEARBY])
          (near.count(true) - 1) >= STYLE * (near.size - 1)
        end

        # What lies on both sides of a place.
        T::Sig::WithoutRuntime.sig {
          params(list: T::Array[Float], index: Integer, reach: Integer).returns(T::Array[Float])
        }
        def beside(list, index, reach:)
          T.must(list[[index - reach, 0].max...index]) + (list[index + 1, reach] || [])
        end

        T::Sig::WithoutRuntime.sig { params(list: T::Array[Float]).returns(Float) }
        def middle(list) = T.must(list.sort[list.size / 2])

        T::Sig::WithoutRuntime.sig do
          params(kind: Symbol, index: Integer, sure: Float, to: Integer, pitch: T.nilable(Integer))
            .returns(Oddity)
        end
        def oddity(kind, index, sure:, to: index, pitch: nil)
          here, last = moment(index), moment(to)
          stop = moments[to + 1]&.tick || last.measure.stop
          Oddity.new(
            kind:,
            measure: here.measure.number,
            last_measure: last.measure.number,
            tick: here.tick,
            stop:,
            sure: sure.clamp(0.0, 1.0),
            pitch:
          )
        end
      end
    end
  end
end

require_relative "oddities/rhythm"
require_relative "oddities/harmony"
require_relative "oddities/tune"
require_relative "oddities/flow"
require_relative "oddities/recurrence"
