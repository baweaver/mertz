# typed: strict
# frozen_string_literal: true

module Mertz
  module Songs
    # Finds the pickup of a MIDI file that begins with one and doesn't say so. All of its barlines are off by that much.
    #
    # Four things tend to happen on a barline: the bass is struck, a long note begins, the harmony changes, and many
    # notes come at once. If they all happen in another place of the measure, all through the piece, that is where the
    # barline belongs. Where they don't agree there is no answer, since a piece that is moved for nothing loses more than
    # one that keeps a wrong barline.
    class Upbeat
      extend T::Sig

      # What it looks at, in ticks.
      STEP = EIGHTH

      # How much more has to happen in the other place than on the barline, as a sum over the four in units of their
      # usual spread, and in how many of them that place has to be the first of all. Of 117 scores that have a pickup these
      # find it in 38 when it is hidden, and are never wrong. In 244 that have none they say nothing.
      CLEAR = 3.0
      AGREE = 3

      # In less music than this anything may be chance.
      FEWEST_MEASURES = 8

      # The harmony on both sides of a step, in steps.
      HARMONY = 2

      # For every step of the music, how much it sounds like a beginning.
      Accents = T.type_alias { T::Array[Float] }

      # The length of the pickup in quarter notes, or nil if none is missing.
      T::Sig::WithoutRuntime.sig { params(song: Midi::Song).returns(T.nilable(Float)) }
      def self.in(song)
        # A pickup that is known, or a meter that changes, puts the barlines where somebody wanted them.
        return if song.pickup.positive? || song.meters.map { |meter| meter.drop(1) }.uniq.size > 1

        new(song).call
      end

      T::Sig::WithoutRuntime.sig { params(song: Midi::Song).void }
      def initialize(song)
        @notes = T.let(song.quantised.first, T::Array[Span])
        @steps = T.let(T.must(song.measures(finish: 1).first).length / STEP, Integer)
        @last = T.let((@notes.map { |_, stop, _| stop }.max || 0) / STEP, Integer)
      end

      T::Sig::WithoutRuntime.sig { returns(T.nilable(Float)) }
      def call
        # A rest at the start already says where the barline is.
        return if @last < FEWEST_MEASURES * @steps || struck.fetch(0).empty?

        places = accents.map { |list| by_place(list) }
        sums = places.transpose.map { |place| place.sum(0.0) }
        best = T.must(sums.each_index.max_by { |place| sums.fetch(place) })
        first = places.count { |list| list.fetch(best) == list.max }
        (best * STEP).fdiv(BEAT) if first >= AGREE && sums.fetch(best) - sums.fetch(0) >= CLEAR
      end

      private

      T::Sig::WithoutRuntime.sig { returns(T::Array[Accents]) }
      def accents = [basses, lengths, changes, struck.map { |notes| notes.size.to_f }].map { |list|
        Common::Statistics.standard(list)
      }

      # The mean for each place in a measure.
      T::Sig::WithoutRuntime.sig { params(list: Accents).returns(Accents) }
      def by_place(list)
        (0...@steps).map do |place|
          there = (place..@last).step(@steps).map { |step| list.fetch(step) }
          there.sum(0.0) / there.size
        end
      end

      # The notes that start on each step.
      T::Sig::WithoutRuntime.sig { returns(T::Array[T::Array[Span]]) }
      def struck
        @struck ||= T.let(
          begin
            starts = @notes.select { |start, _, _| (start % STEP).zero? }.group_by { |start, _, _| start / STEP }
            (0..@last).map { |step| starts.fetch(step, []) }
          end,
          T.nilable(T::Array[T::Array[Span]])
        )
      end

      # The pitches that sound on each step.
      T::Sig::WithoutRuntime.sig { returns(T::Array[T::Array[Integer]]) }
      def sounding
        @sounding ||= T.let(
          begin
            all = Array.new(@last + 1) { T.let([], T::Array[Integer]) }
            @notes.each { |start, stop, pitch| all[start / STEP..(stop - 1) / STEP]&.each { |step| step << pitch } }
            all
          end,
          T.nilable(T::Array[T::Array[Integer]])
        )
      end

      # Whether the lowest note for half a measure on each side starts there.
      T::Sig::WithoutRuntime.sig { returns(Accents) }
      def basses
        near = @steps / 2
        lowest = sounding.map(&:min)
        struck.each_with_index.map do |notes, step|
          around = T.must(lowest[[step - near + 1, 0].max...step + near]).compact.min
          around && notes.any? { |_, _, pitch| pitch <= around } ? 1.0 : 0.0
        end
      end

      # The longest note that starts there, up to a measure.
      T::Sig::WithoutRuntime.sig { returns(Accents) }
      def lengths
        struck.map { |notes| [notes.map { |start, stop, _| stop - start }.max || 0, @steps * STEP].min.to_f }
      end

      # How different the harmony is from that before.
      T::Sig::WithoutRuntime.sig { returns(Accents) }
      def changes
        (0..@last).map { |step|
          step.zero? ? 0.0 : 1 - alike(names([step - HARMONY, 0].max...step), names(step...step + HARMONY))
        }
      end

      # How often each of the twelve notes sounds.
      T::Sig::WithoutRuntime.sig { params(steps: T::Range[Integer]).returns(T::Hash[Integer, Integer]) }
      def names(steps) = T.must(sounding[steps]).flatten.map { |pitch| pitch % OCTAVE }.tally

      # From 0 to 1, which it is too where nothing sounds.
      T::Sig::WithoutRuntime.sig {
        params(one: T::Hash[Integer, Integer], other: T::Hash[Integer, Integer]).returns(Float)
      }
      def alike(one, other)
        sizes = [one, other].map { |names| Math.sqrt(names.values.sum { |times| times * times }) }
        return 1.0 if sizes.any?(&:zero?)

        one.sum(0.0) { |name, times| times * other.fetch(name, 0) } / sizes.reduce(:*)
      end
    end
  end
end
