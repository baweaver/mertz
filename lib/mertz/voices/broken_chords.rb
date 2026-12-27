# typed: strict
# frozen_string_literal: true

module Mertz
  module Voices
    # Notes that only run through a broken chord while something slower sings, as the right hand does in the
    # middle of Chopin's "Wrong Note" étude. They are quick, as long as each other, and leap. A piece that is
    # nothing but a broken chord has its tune in it, so there none are found.
    module BrokenChords
      extend T::Sig

      # So many notes in a row make one, each less than half a beat after the last, and further than a step.
      RUN = 6
      QUICK = T.let(BEAT / 2, Integer)
      STEP = 2

      # The share of its moves that may be steps.
      STEPS = 0.2

      # In ticks: how long the notes are that sing, and how much of the time around a run they have to fill.
      LONG = T.let(BEAT * 3 / 4, Integer)
      FILLED = 0.5

      # The notes that are part of one, as where they start and their pitch. notes come in order of time.
      sig { params(notes: T::Array[Span]).returns(T::Set[Strike]) }
      def self.in(notes)
        singing = notes.select { |start, stop, _| stop - start >= LONG }
        runs = runs_in(notes.reject { |start, stop, _| stop - start >= LONG })
        runs.select { |run| sung_over?(run, singing) }.flatten(1).to_set { |start, _, pitch| [start, pitch] }
      end

      # Moments that follow each other evenly, with all of their notes.
      sig { params(notes: T::Array[Span]).returns(T::Array[T::Array[Span]]) }
      def self.runs_in(notes)
        moments = notes.group_by(&:first).values
        gaps = moments.each_cons(2).map { |one, other| start_of(T.must(other)) - start_of(T.must(one)) }
        runs = moments.each_index.slice_when { |one, _|
          gaps.fetch(one) >= QUICK || (one.positive? && gaps[one] != gaps[one - 1])
        }
        runs
          .map { |indexes| indexes.map { |index| moments.fetch(index) } }
          .select { |run| leaping?(run) }
          .map { |run| run.flatten(1) }
      end

      sig { params(moment: T::Array[Span]).returns(Integer) }
      def self.start_of(moment) = moment.fetch(0).first

      sig { params(run: T::Array[T::Array[Span]]).returns(T::Boolean) }
      def self.leaping?(run)
        return false if run.size < RUN

        tops = run.map { |moment| T.must(moment.map(&:last).max) }
        tops.each_cons(2).count { |one, other| (T.must(other) - T.must(one)).abs <= STEP } <= STEPS * (tops.size - 1)
      end

      # Whether long notes fill most of the time around it.
      sig { params(run: T::Array[Span], singing: T::Array[Span]).returns(T::Boolean) }
      def self.sung_over?(run, singing)
        from, to = run.fetch(0).first, T.must(run.map { |_, stop, _| stop }.max)
        near = singing.select { |start, stop, _| stop > from && start < to }
        near.map { |start, stop, _| [stop, to].min - [start, from].max }.sum >= FILLED * (to - from)
      end
    end
  end
end
