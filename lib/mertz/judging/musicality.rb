# typed: strict
# frozen_string_literal: true

require "yaml"

module Mertz
  module Judging
    # How much a tab sounds like music that somebody wrote, from 0 to 100. It knows nothing about beauty.
    #
    # Sources
    # Every question has a name and says whose it is, in Heuristics.credits. Those about form are other
    # people's, and each file in heuristics/ says how it works and why it was chosen.
    #
    # Method
    # It asks questions that written arrangements answer in one way and wrong ones in another. Each has a scale: an
    # arrangement that does as well as half of those written gets everything for it, and more earns nothing, or the
    # smoothest music would be the best, and it isn't. The answers are weighed by how often each tells written music
    # from the rest, and data/musicality.yml has the weights.
    #
    # Why it is like this
    # Music without mistakes can still be lifeless, so Life counts for more than all the others.
    #
    # No single question can be trusted, and neither can all of them. An arranger who knows them will learn to please
    # them, and ours did: its adaptations got better marks and sounded worse. So no arrangement is made to please this.
    # It is there to find mistakes. What tells 319 written arrangements from the same music with mistakes in it is
    # whether a listener could know what comes next, and whether anything comes back.
    class Musicality
      extend T::Sig

      DATA = T.let(File.expand_path("../../../data/musicality.yml", __dir__), String)

      # Semitones: a leap, a wide one, and as far as it matters.
      LEAP = 5
      FIFTH = 7
      FURTHEST = 12

      # Semitones back after a leap that make up for it, and between the tune and what is under it.
      STEP_BACK = 4
      ROOM = 3

      # Notes on each side that make up the register, and in a shape.
      NEARBY = 12
      SHAPE = 3

      # Two notes that rub.
      RUBS = T.let([1, 13].freeze, T::Array[Integer])

      # A tune needs this many notes to be judged.
      FEWEST = 12

      # Ticks: what joins two notes, and how far back a note may still ring.
      JOINED = 2
      RINGING = T.let(4 * BEAT, Integer)

      # In ticks: how soon the same note comes again in a stutter.
      STUTTER = T.let(BEAT / 4, Integer)

      # The shortest gap that is told from none, in seconds.
      SHORTEST = 0.01

      # What life counts for in the score, next to everything else. It is as much as a listener needed in order to
      # be agreed with, on versions of 13 songs, which it was set by.
      LIVING = T.let(2 / 3.0, Float)

      # What a question belongs to.
      PARTS = T.let(
        {
          form: %i[
            auto_similarity
            short_structure
            middling_structure
            long_structure
            motifs_in_place
            compression
            familiar_chords
            expectation
          ],
          tune: %i[
            shapes
            steps
            no_wide_leaps
            no_hops
            register
            turns_back
            joined
            above
            room
            direction
            long_on_beats
            zipf
          ],
          rhythm: %i[tune_rhythms grooving_similarity shared_rhythms like_before every_beat even no_stutters],
          sound: %i[rings no_rubs pitch_clarity key_clarity scale_consistency],
          life: %i[contrast harmony variety]
        }.freeze,
        T::Hash[Symbol, T::Array[Symbol]]
      )

      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(Musicality) }
      def self.of(tab) = new(Oddities.moments(tab))

      # Question => its weight, and the values that are worth nothing and everything.
      T::Sig::WithoutRuntime.sig { returns(T::Hash[Symbol, [Float, Float, Float]]) }
      def self.scales
        @scales ||= T.let(
          YAML.load_file(DATA, symbolize_names: true),
          T.nilable(T::Hash[Symbol, [Float, Float, Float]])
        )
      end

      T::Sig::WithoutRuntime.sig { params(moments: Oddities::Moments).void }
      def initialize(moments)
        @moments = moments
        @measures = T.let(moments.to_h { |one| [one.tick, one.measure] }, T::Hash[Integer, Songs::Measure])
        @tune = T.let(
          moments.filter_map { |one| one.notes.find(&:tune)&.then { |note| [one.tick, note.stop, note.pitch] } },
          T::Array[Span]
        )
        @moves = T.let(
          @tune.each_cons(2).map { |one, other| T.must(other).last - T.must(one).last },
          T::Array[Integer]
        )
      end

      # What is right and what is alive, multiplied, since neither makes up for the other.
      T::Sig::WithoutRuntime.sig { returns(Integer) }
      def score
        right = worth(PARTS.except(:life).values.flatten)
        return right unless answers.key?(:contrast)

        (worth(PARTS.fetch(:life)).to_f ** LIVING * right.to_f ** (1 - LIVING)).to_f.round
      end

      # The same for the form, the tune, the rhythm, the sound and the life in it.
      T::Sig::WithoutRuntime.sig { returns(T::Hash[Symbol, Integer]) }
      def parts = PARTS.transform_values { |questions| worth(questions) }

      T::Sig::WithoutRuntime.sig { returns(String) }
      def to_s = "#{score} (#{parts.map { |name, value| "#{name} #{value}" }.join(", ")})"

      # The answers as they are measured, by question.
      T::Sig::WithoutRuntime.sig { returns(T::Hash[Symbol, Float]) }
      def answers
        @answers ||= T.let(
          @tune.size < FEWEST ? {} : {
            **line,
            **voice,
            **rhythm,
            **sound,
            **Heuristics.answers(@moments),
            **Life.new(@moments, tune: @tune).answers
          },
          T.nilable(T::Hash[Symbol, Float])
        )
      end

      # From 0 to 100 for each question that was asked, the ones that count most first.
      T::Sig::WithoutRuntime.sig { returns(T::Hash[Symbol, Integer]) }
      def by_question
        asked = Musicality.scales.keys.select { |name| answers.key?(name) }
        asked.sort_by { |name| -Musicality.scales.fetch(name).first }.to_h { |name| [name, worth([name])] }
      end

      private

      T::Sig::WithoutRuntime.sig { params(questions: T::Array[Symbol]).returns(Integer) }
      def worth(questions)
        asked = Musicality.scales.select { |name, _| questions.include?(name) && answers.key?(name) }
        return 0 if asked.empty?

        total = asked.sum(0.0) { |name, (weight, none, full)|
          weight * ((answers.fetch(name) - none) / (full - none)).clamp(0.0, 1.0)
        }
        (100 * total / asked.sum(0.0) { |_, (weight, _, _)| weight }).round
      end

      T::Sig::WithoutRuntime.sig {
        params(list: T::Array[T.untyped], blk: T.proc.params(one: T.untyped).returns(T.untyped)).returns(Float)
      }
      def share(list, &blk) = list.empty? ? 1.0 : list.count(&blk).fdiv(list.size)

      # How the tune moves.
      T::Sig::WithoutRuntime.sig { returns(T::Hash[Symbol, Float]) }
      def line
        turns = turns_of(@moves)
        leaps = turns.select { |one, _| one.abs > LEAP }
        shapes = @moves.each_cons(SHAPE).to_a
        times = shapes.tally
        {
          shapes: share(shapes) { |shape| times.fetch(shape) > 1 },
          steps: -@moves.sum(0.0) { |move| [move.abs, FURTHEST].min } / @moves.size,
          no_wide_leaps: share(@moves) { |move| move.abs <= FIFTH },
          no_hops: share(turns) { |one, other| [one.abs, other.abs].min <= LEAP || (one * other).positive? },
          turns_back: share(leaps) { |one, other| one * other <= 0 && other.abs <= STEP_BACK },
          direction: share(turns) { |one, other| one * other >= 0 },
          register: -away.sum(0.0) / away.size
        }
      end

      T::Sig::WithoutRuntime.sig { params(moves: T::Array[Integer]).returns(T::Array[[Integer, Integer]]) }
      def turns_of(moves) = moves.each_cons(2).map { |one, other| [T.must(one), T.must(other)] }

      # How far each note of the tune is from the middle of those around it.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
      def away
        pitches = @tune.map(&:last)
        pitches.each_with_index.map do |pitch, index|
          near = T.must(pitches[[index - NEARBY, 0].max..index + NEARBY]).sort
          (pitch - T.must(near[near.size / 2])).abs
        end
      end

      # How the tune stands out from the rest.
      T::Sig::WithoutRuntime.sig { returns(T::Hash[Symbol, Float]) }
      def voice
        together = @moments.filter_map { |one|
          tune, others = one.notes.partition(&:tune).map { |notes| notes.map(&:pitch) }
          [T.must(tune).first, T.must(others).max] if T.must(tune).any? && T.must(others).any?
        }
        long = @tune.select { |start, stop, _| stop - start >= BEAT }
        {
          joined: share(@tune.each_cons(2).to_a) { |one, other| one[1] >= other[0] - JOINED },
          above: share(together) { |tune, highest| tune >= highest },
          room: share(together) { |tune, highest| tune - highest >= ROOM },
          long_on_beats: share(long) { |start, _, _| @measures.fetch(start).on_beat?(start) }
        }
      end

      T::Sig::WithoutRuntime.sig { returns(T::Hash[Symbol, Float]) }
      def rhythm
        places = @moments.group_by { |one| one.measure.number }.values.map { |inside|
          [T.must(inside.first).measure, inside.map { |one| one.tick - one.measure.start }]
        }
        alike = places.each_cons(2).map { |one, other| shared(T.must(one).last, T.must(other).last) }
        beats = places.map { |measure, struck|
          wanted = measure.beat_places
          (wanted & struck).size.fdiv(wanted.size)
        }
        {
          shared_rhythms: shared_rhythms(places.map(&:last)),
          like_before: average(alike),
          every_beat: average(beats),
          even: -average(unevenness),
          no_stutters: 1 - stutters
        }
      end

      # The share of the measures whose rhythm comes again somewhere. Nothing else tells written music from
      # what was heard in a recording as surely.
      T::Sig::WithoutRuntime.sig { params(rhythms: T::Array[T::Array[Integer]]).returns(Float) }
      def shared_rhythms(rhythms)
        times = rhythms.tally
        share(rhythms) { |rhythm| times.fetch(rhythm) > 1 }
      end

      # The share of the notes that were struck a sixteenth note before, or less.
      T::Sig::WithoutRuntime.sig { returns(Float) }
      def stutters
        starts = Hash.new { |hash, pitch| hash[pitch] = [] }
        @moments.each { |one| one.notes.each { |note| starts[note.pitch] << one.tick } }
        again = starts.values.sum { |ticks| ticks.each_cons(2).count { |one, other| other - one <= STUTTER } }
        again.fdiv(starts.values.sum(&:size))
      end

      # The share of the places in two measures that they have in common.
      T::Sig::WithoutRuntime.sig { params(one: T::Array[Integer], other: T::Array[Integer]).returns(Float) }
      def shared(one, other) = (one & other).size.fdiv((one | other).size)

      # In doublings, from each gap to the next.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Float]) }
      def unevenness
        gaps = @moments.each_cons(2).map { |one, other| [T.must(other).seconds - T.must(one).seconds, SHORTEST].max }
        gaps.each_cons(2).map { |one, other| Math.log2(T.must(other) / T.must(one)).abs }
      end

      T::Sig::WithoutRuntime.sig { params(list: T::Array[Float]).returns(Float) }
      def average(list) = list.sum(0.0) / [list.size, 1].max

      T::Sig::WithoutRuntime.sig { returns(T::Hash[Symbol, Float]) }
      def sound
        long = @moments.sum(0.0) { |one| one.notes.sum(0) { |note| note.stop - one.tick } }
        {
          rings: long / T.must(@moments.last).measure.stop,
          no_rubs: share(@moments.each_with_index.to_a) { |one, index| !rubs?(one, index) }
        }
      end

      # Whether two notes a semitone apart sound at once.
      T::Sig::WithoutRuntime.sig { params(here: Oddities::Moment, index: Integer).returns(T::Boolean) }
      def rubs?(here, index)
        before = T.must(@moments[0...index]).reverse.take_while { |one| one.tick > here.tick - RINGING }
        still = before.flat_map { |one| one.notes.select { |note| note.stop > here.tick } }.map(&:pitch)
        [*still, *here.notes.map(&:pitch)].uniq.combination(2).any? { |pair|
          low, high = pair.minmax
          RUBS.include?(T.must(high) - T.must(low))
        }
      end
    end
  end
end
