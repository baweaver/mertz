# typed: strict
# frozen_string_literal: true

module Mertz
  module Voices
    # Keeps a tune in one of the two strands of a figure that goes back and forth between them.
    #
    # In Chopin's "Wrong Note" étude the hand strikes a high note and then a low one, over and over. A line that
    # takes a high note here and a low one there is as smooth as any, and nobody hears it. Whether a note is in the
    # tune depends on what the notes around it do: where most of them hop, the tune is what lies on top.
    class Strands
      extend T::Sig

      # In ticks: how far a note looks around.
      NEAR = BAR

      # Semitones that are a hop, if the tune comes right back.
      HOP = 5

      # The share of the notes around that hop, from which on it is a figure of two strands.
      WOVEN = 0.5

      # Semitones from a note under the tune to the one of the lower strand that it leads to.
      STEP = 2

      # Semitones between the strands at most.
      WIDEST = 11

      # In ticks: how soon the lower strand answers the upper one.
      SOON = T.let(BEAT / 2, Integer)

      # Notes that are needed to tell.
      FEWEST = 6

      # notes come in order of time, and places are those of the tune.
      T::Sig::WithoutRuntime.sig { params(notes: T::Array[Span], places: T::Array[Integer]).void }
      def initialize(notes, places:)
        @notes = notes
        @places = places
      end

      # The places of the tune, with only the upper strand where there are two.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
      def call
        top = highest
        upper = @places.map { |place| woven.include?(start(place)) ? top.fetch(start(place)) : place }.uniq
        kept = without_low(upper)
        (kept | (upper - kept).filter_map { |low| above(low, top) }).sort_by { |place| start(place) }
      end

      # The places of the rest of such a figure: the lower strand, and what leads to it. It goes where the tune goes.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
      def figure
        tune = call
        ticks = (woven | highest.keys.select { |tick| amid?(tick) }).sort
        low = answers(tune)
        ([*low, *low.flat_map { |place| leading_to(place, ticks:) }].uniq - tune).sort
      end

      private

      # The notes of the lower strand, whether the line went through them or not: the highest where the tune has none,
      # shortly after a note of it that lies not too far above.
      T::Sig::WithoutRuntime.sig { params(tune: T::Array[Integer]).returns(T::Array[Integer]) }
      def answers(tune)
        sung = tune.to_h { |place| [start(place), pitch(place)] }
        highest.filter_map do |tick, place|
          next if sung.key?(tick) || !amid?(tick)

          before = (tick - SOON...tick).filter_map { |at| sung[at] }.last
          place if before && (before - pitch(place)).between?(HOP, WIDEST)
        end
      end

      # Whether the tune goes back and forth around there.
      T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(T::Boolean) }
      def amid?(tick)
        @ticks ||= T.let(woven.sort, T.nilable(T::Array[Integer]))
        following = @ticks.bsearch_index { |at| at >= tick } || @ticks.size
        near = [(@ticks[following - 1] if following.positive?), @ticks[following]].compact
        near.any? { |at| (at - tick).abs <= BEAT }
      end

      # The notes right before one of the lower strand that are a step from it, such as the wrong notes of the étude.
      T::Sig::WithoutRuntime.sig { params(low: Integer, ticks: T::Array[Integer]).returns(T::Array[Integer]) }
      def leading_to(low, ticks:)
        before = ticks[(ticks.bsearch_index { |tick| tick >= start(low) } || 0) - 1]
        @notes.each_index.select { |other|
          start(other) == before && (pitch(other) - pitch(low)).abs.between?(1, STEP)
        }
      end

      # The highest note just before one of the lower strand, which the line may have missed.
      T::Sig::WithoutRuntime.sig { params(low: Integer, top: T::Hash[Integer, Integer]).returns(T.nilable(Integer)) }
      def above(low, top)
        near = (start(low) - SOON...start(low)).filter_map { |tick| top[tick] }
        place = near.max_by { |one| pitch(one) }
        place if place && pitch(place) - pitch(low) >= HOP
      end

      # The ticks of the tune at which it goes back and forth.
      T::Sig::WithoutRuntime.sig { returns(T::Set[Integer]) }
      def woven
        @woven ||= T.let(
          begin
            top = highest
            around = Common::Surroundings.along(@places, at: starts(@places), within: NEAR) { true }
            answers = around.ask { |_, near, index| woven?([index, *near], top) }
            @places.each_with_index.select { |_, index| answers.fetch(index) }.to_set { |place, _| start(place) }
          end,
          T.nilable(T::Set[Integer])
        )
      end

      T::Sig::WithoutRuntime.sig { params(place: Integer).returns(Integer) }
      def start(place) = T.must(@notes[place]).first

      T::Sig::WithoutRuntime.sig { params(place: Integer).returns(Integer) }
      def pitch(place) = T.must(@notes[place]).last

      T::Sig::WithoutRuntime.sig { params(places: T::Array[Integer]).returns(T::Array[Integer]) }
      def starts(places) = places.map { |place| start(place) }

      # Tick => the place of the highest note that starts there.
      T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, Integer]) }
      def highest
        @notes.each_index.group_by { |place| start(place) }.transform_values { |struck|
          T.must(struck.max_by { |place| pitch(place) })
        }
      end

      # Whether the tops of these moments go back and forth. indexes are places in the tune.
      T::Sig::WithoutRuntime.sig {
        params(indexes: T::Array[Integer], top: T::Hash[Integer, Integer]).returns(T::Boolean)
      }
      def woven?(indexes, top)
        tops = indexes.sort.map { |index| top.fetch(start(@places.fetch(index))) }
        return false if tops.size < FEWEST

        hops = tops.each_cons(3).count { |one| hop?(one.fetch(0), one.fetch(1), one.fetch(2)) }
        hops >= WOVEN * (tops.size - 2)
      end

      # Whether it leaps away and comes back, one way or the other so soon that it is one hand going back and forth.
      # All three are places.
      T::Sig::WithoutRuntime.sig { params(before: Integer, here: Integer, after: Integer).returns(T::Boolean) }
      def hop?(before, here, after)
        away, back = pitch(here) - pitch(before), pitch(here) - pitch(after)
        soon = [start(here) - start(before), start(after) - start(here)].min <= SOON
        soon && [away.abs, back.abs].min >= HOP && away.positive? == back.positive?
      end

      # Without the notes of the lower strand, which have a higher one on both sides.
      T::Sig::WithoutRuntime.sig { params(places: T::Array[Integer]).returns(T::Array[Integer]) }
      def without_low(places)
        places
          .each_with_index
          .reject { |place, index|
            before, after = (places[index - 1] if index.positive?), places[index + 1]
            sides = [before, after].compact.select { |side|
              (start(side) - start(place)).abs <= NEAR && woven.include?(start(side))
            }
            woven.include?(start(place)) && sides.any? && sides.all? { |side| pitch(side) - pitch(place) >= HOP }
          }
          .map(&:first)
      end
    end
  end
end
