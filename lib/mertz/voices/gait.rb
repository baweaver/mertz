# typed: strict
# frozen_string_literal: true

module Mertz
  module Voices
    # Whether an accompaniment that has lost notes still walks evenly.
    #
    # A figure can spare its second and fourth sixteenth, as long as it goes without them all the time. When it has them
    # in one beat and not in the next, it limps. So the beats that were struck alike are held against each other,
    # a few measures at a time, and a place in the beat that is empty too often is given up there.
    class Gait
      extend T::Sig

      # A place in the beat stays if so many of its notes are there. In 14 pieces with figures that reviewers read, the
      # pattern changed in 17 of 100 beats. With this it is 9, and with half of the notes 15.
      KEPT = 0.75

      # In ticks: under a note of the tune that waits this long for the next one, a figure is what goes on.
      HELD = T.let(2 * BEAT, Integer)

      # How long a pattern has to hold.
      PHRASE_MEASURES = 4

      # A place in a beat: which measures it is in, when all of that beat is struck, which of those it is, and whether
      # the tune holds a note there.
      Slot = T.type_alias { [Integer, T::Array[Integer], Integer, T::Boolean] }

      # moments are the ticks at which the whole music strikes something, and tune those of its tune.
      T::Sig::WithoutRuntime.sig {
        params(moments: T::Array[Integer], tune: T::Set[Integer], measures: T::Array[Songs::Measure]).void
      }
      def initialize(moments, tune:, measures:)
        @tune = T.let(tune.sort, T::Array[Integer])
        @slots = T.let(
          slots(moments.uniq.sort, measures:).reject { |tick, _| tune.include?(tick) },
          T::Hash[Integer, Slot]
        )
      end

      # Whether the tune only holds a note there, or rests.
      T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(T::Boolean) }
      def held?(tick)
        after = @tune.bsearch_index { |start| start >= tick } || @tune.size
        return false if @tune[after] == tick || after.zero? || after == @tune.size

        @tune.fetch(after) - @tune.fetch(after - 1) >= HELD
      end

      # Which of the ticks that are left are stray notes of a pattern that is mostly gone.
      T::Sig::WithoutRuntime.sig { params(left: T::Set[Integer]).returns(T::Set[Integer]) }
      def stray(left)
        ticks = @slots.keys.group_by { |tick| @slots.fetch(tick) }.values
        ticks.select { |same| same.count { |tick| left.include?(tick) } < KEPT * same.size }.flatten.to_set & left
      end

      private

      # Tick => its place, for everything off the beat.
      T::Sig::WithoutRuntime.sig {
        params(moments: T::Array[Integer], measures: T::Array[Songs::Measure]).returns(T::Hash[Integer, Slot])
      }
      def slots(moments, measures:)
        inside = moments.group_by { |tick| measures.index(Songs::Measure.at(measures, tick:)).to_i }
        inside.each_with_object({}) do |(index, ticks), found|
          measure = measures.fetch(index)
          ticks.group_by { |tick| tick - measure.into_beat(tick) }.each do |beat, struck|
            pattern = struck.map { |tick| tick - beat }
            struck.each { |tick|
              found[tick] = [index / PHRASE_MEASURES, pattern, tick - beat, held?(tick)] if tick > beat
            }
          end
        end
      end
    end
  end
end
