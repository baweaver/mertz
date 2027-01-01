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

      # How many times as long as the rest of a figure a note is that sings on top of it, and how much of the time such
      # notes may fill. With more there is a tune up there already, as in most of Mendelssohn's songs without words.
      SLOWER = 1.5
      ABOVE = 0.25

      # In ticks: a note that stops this soon after another starts doesn't sound under it.
      LOOSE = 6

      # The notes that are part of one, as where they start and their pitch. notes come in order of time.
      T::Sig::WithoutRuntime.sig { params(notes: T::Array[Span]).returns(T::Set[Strike]) }
      def self.in(notes)
        singing = notes.select { |note| long?(note) }
        figures(notes, singing:).flat_map { |run| strikes(run, singing:) }.to_set
      end

      # The moments of each one. singing are the longer notes.
      T::Sig::WithoutRuntime.sig {
        params(notes: T::Array[Span], singing: T::Array[Span]).returns(T::Array[RockingChords::Run])
      }
      def self.figures(notes, singing:)
        [*runs_in(notes), *rocking(notes, singing:)].select { |run|
          filled(run, under(run, singing)) >= FILLED && filled(run, held_in(run, slower(run, notes))) <= ABOVE
        }
      end

      # All that belongs to one, with what its hand holds on the way.
      T::Sig::WithoutRuntime.sig {
        params(run: RockingChords::Run, singing: T::Array[Span]).returns(T::Array[Strike])
      }
      def self.strikes(run, singing:)
        [*run.flatten(1), *held_in(run, singing)].map { |start, _, pitch| [start, pitch] }
      end

      # Chords that a hand rocks between, over a line that sings.
      T::Sig::WithoutRuntime.sig {
        params(notes: T::Array[Span], singing: T::Array[Span]).returns(T::Array[RockingChords::Run])
      }
      def self.rocking(notes, singing:)
        RockingChords.in(notes - singing).select { |run| RockingChords.line?(under(run, singing)) }
      end
      # Moments that follow each other quickly, each with all of its notes, if they leap.
      T::Sig::WithoutRuntime.sig { params(notes: T::Array[Span]).returns(T::Array[T::Array[T::Array[Span]]]) }
      def self.runs_in(notes)
        moments = notes.group_by(&:first).values
        runs = moments.slice_when { |one, other| start_of(other) - start_of(one) >= QUICK }
        even = runs.select { |run| even?(run) }.map { |run|
          run = until_it_stops(run)
          run.map { |moment| moment.reject { |note| long?(note) } }.reject(&:empty?)
        }
        even.select { |run| run.size >= RUN && leaping?(run) }
      end

      T::Sig::WithoutRuntime.sig { params(note: Span).returns(T::Boolean) }
      def self.long?(note) = note[1] - note.first >= LONG

      # Without the start of something else at its end, which comes at another pace.
      T::Sig::WithoutRuntime.sig { params(run: T::Array[T::Array[Span]]).returns(T::Array[T::Array[Span]]) }
      def self.until_it_stops(run)
        waits = run.each_cons(2).map { |one, other| start_of(T.must(other)) - start_of(T.must(one)) }
        uneven = waits.each_cons(2).to_a.reverse.take_while { |one, other| one != other }.size
        uneven.zero? ? run : run.first(run.size - uneven - 1)
      end

      # Whether each moment mostly comes as soon as the last one did. The pace may change on the way.
      T::Sig::WithoutRuntime.sig { params(run: T::Array[T::Array[Span]]).returns(T::Boolean) }
      def self.even?(run)
        waits = run.each_cons(2).map { |one, other| start_of(T.must(other)) - start_of(T.must(one)) }
        waits.each_cons(2).count { |one, other| one == other } >= EVEN * (waits.size - 1)
      end

      T::Sig::WithoutRuntime.sig { params(moment: T::Array[Span]).returns(Integer) }
      def self.start_of(moment) = moment.fetch(0).first

      T::Sig::WithoutRuntime.sig { params(run: T::Array[T::Array[Span]]).returns(T::Boolean) }
      def self.leaping?(run)
        tops = run.map { |moment| T.must(moment.map(&:last).max) }
        tops.each_cons(2).count { |one, other| (T.must(other) - T.must(one)).abs <= STEP } <= STEPS * (tops.size - 1)
      end

      # The notes that last longer than is usual in a figure.
      T::Sig::WithoutRuntime.sig {
        params(run: T::Array[T::Array[Span]], notes: T::Array[Span]).returns(T::Array[Span])
      }
      def self.slower(run, notes)
        lengths = run.flatten(1).map { |start, stop, _| stop - start }.sort
        usual = lengths.fetch(lengths.size / 2)
        notes.select { |start, stop, _| stop - start >= SLOWER * usual }
      end

      # How much of the time of a figure these notes fill.
      T::Sig::WithoutRuntime.sig { params(run: T::Array[T::Array[Span]], notes: T::Array[Span]).returns(Float) }
      def self.filled(run, notes)
        from, to = start_of(run.fetch(0)), T.must(run.flatten(1).map { |_, stop, _| stop }.max)
        last = T.let(from, Integer)
        total = notes.sum { |start, stop, _|
          new = [[stop, to].min - [start, last].max, 0].max
          last = [last, [stop, to].min].max
          new
        }
        total.fdiv(to - from)
      end

      # The longer notes that lie under a figure. Under a tune that sings on top, as in a nocturne, a broken chord is
      # accompaniment that nobody takes for anything else.
      T::Sig::WithoutRuntime.sig {
        params(run: T::Array[T::Array[Span]], singing: T::Array[Span]).returns(T::Array[Span])
      }
      def self.under(run, singing)
        filling = filling(run, singing)
        singing.select { |note| lowest_near(run, note)&.then { |low| note.last <= low && !filling.include?(note) } }
      end

      # Longer notes that the same hand holds on its way: they lie among those of the figure, and not under them, or
      # the figure would have a hole without them.
      T::Sig::WithoutRuntime.sig {
        params(run: T::Array[T::Array[Span]], singing: T::Array[Span]).returns(T::Array[Span])
      }
      def self.held_in(run, singing)
        filling = filling(run, singing)
        singing.select { |note| lowest_near(run, note)&.then { |low| note.last > low || filling.include?(note) } }
      end

      # Notes where a figure pauses that lie nearer to it than to what sounds under them. A pianist holds the first note
      # of each beat, for one, and goes on from there.
      T::Sig::WithoutRuntime.sig {
        params(run: T::Array[T::Array[Span]], singing: T::Array[Span]).returns(T::Set[Span])
      }
      def self.filling(run, singing)
        struck = run.to_set { |moment| start_of(moment) }
        tops = singing.group_by(&:first).reject { |start, _| struck.include?(start) }.values.map { |chord|
          T.must(chord.max_by(&:last))
        }
        tops
          .select { |top|
            low, below = lowest_near(run, top), highest_under(singing, top)
            low && below && (low - top.last).between?(0, top.last - below - 1)
          }
          .to_set
      end

      # The highest pitch under a note that sounds when it starts.
      T::Sig::WithoutRuntime.sig { params(singing: T::Array[Span], note: Span).returns(T.nilable(Integer)) }
      def self.highest_under(singing, note)
        start, _, pitch = note
        singing.filter_map { |from, to, other| other if from <= start && to > start + LOOSE && other < pitch }.max
      end

      # The lowest note of a figure around the start of another one.
      T::Sig::WithoutRuntime.sig { params(run: T::Array[T::Array[Span]], note: Span).returns(T.nilable(Integer)) }
      def self.lowest_near(run, note)
        at = run.bsearch_index { |moment| start_of(moment) >= note.first } || run.size
        near = [(run[at - 1] if at.positive?), run[at], run[at + 1]].compact
        near.select { |moment| (start_of(moment) - note.first).abs < QUICK }.flatten(1).map(&:last).min
      end
    end
  end
end
