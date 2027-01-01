# typed: strict
# frozen_string_literal: true

module Mertz
  module Guitar
    # How a piece can be played up to some point, for all the versions of it that begin alike.
    #
    # An easier version of a tab often has the same notes for many measures before one is gone. What Solver found for
    # those is the same then, since it goes through a piece from the first note to the last.
    class Beginnings
      extend T::Sig

      # How many moments go together. With fewer there is more to remember than it saves.
      PART = 8

      # How many parts to remember, those that were asked for last. That is a dozen versions of a piece of 60 measures.
      MOST = 1_000

      # The ways through a piece up to a moment, and what no hand could play on the way.
      State = T.type_alias { [T::Array[Solver::Path], T::Array[Strike]] }

      T::Sig::WithoutRuntime.sig { void }
      def initialize
        # The number of the beginning before it, and what is in the part => its own number, and the state after it.
        @known = T.let({}, T::Hash[T::Array[T.untyped], [Integer, State]])
        @last = T.let(0, Integer)
      end

      # The state at the end. Each part has everything in it that a fingering depends on, and the block goes on from a state
      # through one of them.
      T::Sig::WithoutRuntime.sig {
        params(
          parts: T::Array[T::Array[T.untyped]],
          state: State,
          go_on: T.proc.params(part: T::Array[T.untyped], state: State).returns(State)
        )
          .returns(State)
      }
      def through(parts, state, &go_on)
        number = 0
        parts.each do |part|
          key = [number, part]
          number, state = @known[key] = @known.delete(key) || [@last += 1, go_on.call(part, state)]
          @known.shift if @known.size > MOST
        end

        state
      end
    end
  end
end
