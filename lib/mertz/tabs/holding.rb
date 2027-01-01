# typed: strict
# frozen_string_literal: true

module Mertz
  module Tabs
    # How long to hold the tune, and where nothing sounds.
    class Holding
      extend T::Sig

      # The grid that a rest starts on. Notes in a file end a little early or late.
      SIXTEENTH = T.let(BEAT / 4, Integer)

      # A note that goes on, on its string.
      class Hold < T::Struct
        const :string, Integer
        const :start, Integer
        const :stop, Integer
      end

      # A stretch of silence.
      Rest = T.type_alias { [Integer, Integer] }

      T::Sig::WithoutRuntime.sig { params(tab: Tab).void }
      def initialize(tab)
        @tab = tab
        @ticks = T.let(tab.steps.map(&:tick), T::Array[Integer])

        # When the last note is over of all that began by each onset.
        latest = 0
        @over = T.let(
          tab.steps.map { |step| latest = T.must([latest, *step.ends.values].max) },
          T::Array[Integer]
        )
      end

      # The notes of the tune that sound on when the next one of another voice is played, and whatever sounds
      # over a barline with no new note behind it.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Hold]) }
      def holds
        @holds ||= T.let(
          @tab.steps.flat_map { |step|
            step.shape.places.filter_map { |pitch, string, _|
              stop = step.ends.fetch(pitch, step.tick)
              tune = @tab.markings.lead[step.tick] == pitch
              if (tune && outlasts?(step.tick, stop)) || over?(step.tick, stop)
                Hold.new(string:, start: step.tick, stop:)
              end
            }
          },
          T.nilable(T::Array[Hold])
        )
      end

      # Where nothing sounds before the first onset of a measure, or for a beat or more after one.
      T::Sig::WithoutRuntime.sig { params(measure: Songs::Measure).returns(T::Array[Rest]) }
      def rests(measure)
        inside = @ticks.select { |tick| measure.include?(tick) }
        opening = silence(measure.start, inside.first || measure.stop, least: SIXTEENTH)
        later = [*inside, measure.stop].each_cons(2).map { |tick, following|
          silence(T.must(tick), T.must(following), least: BEAT)
        }
        [opening, *later].compact
      end

      private

      T::Sig::WithoutRuntime.sig { params(from: Integer, to: Integer, least: Integer).returns(T.nilable(Rest)) }
      def silence(from, to, least:)
        index = @ticks.rindex { |tick| tick <= from }
        over = index ? T.must(@over[index]) : 0
        start = [from, (over.fdiv(SIXTEENTH)).ceil * SIXTEENTH].max
        [start, to] if to - start >= least
      end

      T::Sig::WithoutRuntime.sig { params(start: Integer, stop: Integer).returns(T::Boolean) }
      def outlasts?(start, stop)
        following = @ticks.bsearch { |tick| tick > start }
        !following.nil? && stop - following >= SIXTEENTH
      end

      # Whether a note goes on past a barline where nothing is struck.
      T::Sig::WithoutRuntime.sig { params(start: Integer, stop: Integer).returns(T::Boolean) }
      def over?(start, stop)
        bare.any? { |bar| bar > start && stop - bar >= SIXTEENTH }
      end

      # Where a measure begins without a note.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
      def bare
        @bare ||= T.let(@tab.measures.map(&:start) - @ticks, T.nilable(T::Array[Integer]))
      end
    end
  end
end
