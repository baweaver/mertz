# typed: strict
# frozen_string_literal: true

module Mertz
  module Voices
    # Notes that only run through a broken chord while something slower sings, as the right hand does in the
    # middle of Chopin's "Wrong Note" étude. They are quick and leap. A piece that is nothing but a broken chord has
    # its tune in it, so there none are found.
    #
    # A figure is judged as a whole, for as long as it runs on. Measure by measure it would be accompaniment here
    # and the tune there, whenever the hand takes a step or the slower voice rests, and the music would lurch.
    module BrokenChords
      extend T::Sig

      # So many moments make one, each less than half a beat after the last, and further than a step.
      RUN = 6
      QUICK = T.let(BEAT / 2, Integer)
      STEP = 2

      # The share of its moments that come as soon as the ones before them.
      EVEN = 0.6

      # The share of its moves that may be steps.
      STEPS = 0.35

      # In ticks: how long the notes are that sing, and how much of the time under a figure they have to fill.
      LONG = T.let(BEAT * 3 / 4, Integer)
      FILLED = 0.5

      # The notes that are part of one, as where they start and their pitch. notes come in order of time.
      sig { params(notes: T::Array[Span]).returns(T::Set[Strike]) }
      def self.in(notes)
        singing = notes.select { |note| long?(note) }
        figures = runs_in(notes).select { |run| sung_under?(run.flatten(1), singing) }
        figures.flat_map { |run| [*run.flatten(1), *held_in(run, singing)] }.to_set { |start, _, pitch|
          [start, pitch]
        }
      end

      # Moments that follow each other quickly, each with all of its notes, if they leap.
      sig { params(notes: T::Array[Span]).returns(T::Array[T::Array[T::Array[Span]]]) }
      def self.runs_in(notes)
        moments = notes.group_by(&:first).values
        runs = moments.slice_when { |one, other| start_of(other) - start_of(one) >= QUICK }
        even = runs.select { |run| even?(run) }.map { |run|
          run = until_it_stops(run)
          run.map { |moment| moment.reject { |note| long?(note) } }.reject(&:empty?)
        }
        even.select { |run| run.size >= RUN && leaping?(run) }
      end

      sig { params(note: Span).returns(T::Boolean) }
      def self.long?(note) = note[1] - note.first >= LONG

      # Without the start of something else at its end, which comes at another pace.
      sig { params(run: T::Array[T::Array[Span]]).returns(T::Array[T::Array[Span]]) }
      def self.until_it_stops(run)
        waits = run.each_cons(2).map { |one, other| start_of(T.must(other)) - start_of(T.must(one)) }
        uneven = waits.each_cons(2).to_a.reverse.take_while { |one, other| one != other }.size
        uneven.zero? ? run : run.first(run.size - uneven - 1)
      end

      # Whether each moment mostly comes as soon as the last one did. The pace may change on the way.
      sig { params(run: T::Array[T::Array[Span]]).returns(T::Boolean) }
      def self.even?(run)
        waits = run.each_cons(2).map { |one, other| start_of(T.must(other)) - start_of(T.must(one)) }
        waits.each_cons(2).count { |one, other| one == other } >= EVEN * (waits.size - 1)
      end

      sig { params(moment: T::Array[Span]).returns(Integer) }
      def self.start_of(moment) = moment.fetch(0).first

      sig { params(run: T::Array[T::Array[Span]]).returns(T::Boolean) }
      def self.leaping?(run)
        tops = run.map { |moment| T.must(moment.map(&:last).max) }
        tops.each_cons(2).count { |one, other| (T.must(other) - T.must(one)).abs <= STEP } <= STEPS * (tops.size - 1)
      end

      # Whether long notes fill most of the time.
      sig { params(run: T::Array[Span], singing: T::Array[Span]).returns(T::Boolean) }
      def self.sung_under?(run, singing)
        from, to = run.fetch(0).first, T.must(run.map { |_, stop, _| stop }.max)
        filled = T.let(from, Integer)
        total = singing.sum { |start, stop, _|
          new = [[stop, to].min - [start, filled].max, 0].max
          filled = [filled, [stop, to].min].max
          new
        }
        total >= FILLED * (to - from)
      end

      # Longer notes that the same hand holds on its way: they lie among those of the figure, and not under them.
      sig { params(run: T::Array[T::Array[Span]], singing: T::Array[Span]).returns(T::Array[Span]) }
      def self.held_in(run, singing)
        singing.select do |start, _, pitch|
          at = run.bsearch_index { |moment| start_of(moment) >= start } || run.size
          near = [(run[at - 1] if at.positive?), run[at], run[at + 1]].compact.select { |moment|
            (start_of(moment) - start).abs < QUICK
          }
          near.any? && pitch > T.must(near.flatten(1).map(&:last).min)
        end
      end
    end
  end
end
