# typed: strict
# frozen_string_literal: true

module Mertz
  module Tabs
    # The meters and tempos that a page prints: at the start, and where they change.
    class Signs
      extend T::Sig

      Meter = T.type_alias { [Integer, Integer] }

      # The largest numbers that composers write. More is a cadenza, or a length that a program rounded.
      MOST_BEATS = 24
      SHORTEST_BEAT = 32

      T::Sig::WithoutRuntime.sig { params(tab: Tab).void }
      def initialize(tab)
        @tab = tab
      end

      # Where a measure starts => its meter.
      T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, Meter]) }
      def meters
        printed = T.let(nil, T.nilable(Meter))
        runs.each_with_index.with_object({}) do |(run, index), found|
          meter = T.must(run.first).meter
          meter = T.must(T.must(runs[1]).first).meter if index.zero? && upbeat?(run)
          next if meter == printed || odd?(meter) || (index.positive? && split?(run, index:))

          found[T.must(run.first).start] = printed = meter
        end
      end

      # Tick => quarter notes a minute. The first tempo is always there, and one that was printed last isn't again.
      T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, Integer]) }
      def tempos
        marks = @tab.tempo_marks
        marks = @tab.clock.tempos.first(1) if marks.empty?
        rounded = marks.map { |tick, bpm| [tick.round, bpm.round] }
        # What it starts at may come a little after the first note.
        rounded[0] = [T.must(@tab.measures.first).start, T.must(rounded.first).last]
        rounded.chunk_while { |one, other| one.last == other.last }.to_h { |same| T.must(same.first) }
      end

      private

      # Measures in a row with one meter.
      T::Sig::WithoutRuntime.sig { returns(T::Array[T::Array[Songs::Measure]]) }
      def runs
        @runs ||= T.let(
          @tab.measures.slice_when { |one, other| one.meter != other.meter }.to_a,
          T.nilable(T::Array[T::Array[Songs::Measure]])
        )
      end

      T::Sig::WithoutRuntime.sig { params(meter: Meter).returns(T::Boolean) }
      def odd?(meter) = meter.first > MOST_BEATS || meter.last > SHORTEST_BEAT

      # Whether it is one short measure that leads into the first full one. Files write a pickup as a meter.
      T::Sig::WithoutRuntime.sig { params(run: T::Array[Songs::Measure]).returns(T::Boolean) }
      def upbeat?(run)
        full = runs[1]&.first
        run.one? && !full.nil? && T.must(run.first).length < full.length
      end

      # Whether it is part of a measure that was split at a repeat, an upbeat to a new section, which has no more
      # than a beat, or a last measure that gives up what the pickup took.
      T::Sig::WithoutRuntime.sig { params(run: T::Array[Songs::Measure], index: Integer).returns(T::Boolean) }
      def split?(run, index:)
        measure = T.must(run.first)
        return false unless run.one?
        return true if measure.length <= BEAT || halves?(index - 1) || halves?(index)

        runs[index + 1].nil? && measure.length < T.must(T.must(runs[index - 1]).last).length
      end

      # Whether this and the next are one measure of what is before them.
      T::Sig::WithoutRuntime.sig { params(index: Integer).returns(T::Boolean) }
      def halves?(index)
        one, other = runs[index], runs[index + 1]
        return false if index.zero? || one.nil? || other.nil? || one.size > 1 || other.size > 1

        full = T.must(T.must(runs[index - 1]).last)
        T.must(one.first).length + T.must(other.first).length == full.length
      end
    end
  end
end
