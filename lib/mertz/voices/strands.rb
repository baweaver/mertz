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

      # Semitones between two notes that one hand strikes together.
      WIDEST = 10

      # Notes that are needed to tell.
      FEWEST = 6

      # notes come in order of time, and places are those of the tune.
      sig { params(notes: T::Array[Span], places: T::Array[Integer]).void }
      def initialize(notes, places:)
        @notes = notes
        @places = places
      end

      # The places of the tune, with only the upper strand where there are two.
      sig { returns(T::Array[Integer]) }
      def call
        top = highest
        without_low(@places.map { |place| woven.include?(start(place)) ? top.fetch(start(place)) : place }.uniq)
      end

      # The places of the rest of such a figure. It goes where the tune goes.
      sig { returns(T::Array[Integer]) }
      def figure
        tune = call.to_set
        low = @places.select { |place| woven.include?(start(place)) }.to_h { |place|
          [start(place), pitch(place) - WIDEST]
        }
        @notes.each_index.select { |place|
          from = low[start(place)]
          from && pitch(place) >= from && !tune.include?(place)
        }
      end

      private

      # The ticks of the tune at which it goes back and forth.
      sig { returns(T::Set[Integer]) }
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

      sig { params(place: Integer).returns(Integer) }
      def start(place) = T.must(@notes[place]).first

      sig { params(place: Integer).returns(Integer) }
      def pitch(place) = T.must(@notes[place]).last

      sig { params(places: T::Array[Integer]).returns(T::Array[Integer]) }
      def starts(places) = places.map { |place| start(place) }

      # Tick => the place of the highest note that starts there.
      sig { returns(T::Hash[Integer, Integer]) }
      def highest
        @notes.each_index.group_by { |place| start(place) }.transform_values { |struck|
          T.must(struck.max_by { |place| pitch(place) })
        }
      end

      # Whether the tops of these moments go back and forth. indexes are places in the tune.
      sig { params(indexes: T::Array[Integer], top: T::Hash[Integer, Integer]).returns(T::Boolean) }
      def woven?(indexes, top)
        tops = indexes.sort.map { |index| pitch(top.fetch(start(@places.fetch(index)))) }
        return false if tops.size < FEWEST

        hops = tops.each_cons(3).count { |one| hop?(one.fetch(0), one.fetch(1), one.fetch(2)) }
        hops >= WOVEN * (tops.size - 2)
      end

      # Whether it leaps away and comes back.
      sig { params(before: Integer, here: Integer, after: Integer).returns(T::Boolean) }
      def hop?(before, here, after)
        away, back = here - before, here - after
        [away.abs, back.abs].min >= HOP && away.positive? == back.positive?
      end

      # Without the notes of the lower strand, which have a higher one on both sides.
      sig { params(places: T::Array[Integer]).returns(T::Array[Integer]) }
      def without_low(places)
        places
          .each_with_index
          .reject { |place, index|
            before, after = (places[index - 1] if index.positive?), places[index + 1]
            sides = [before, after].compact
            woven.include?(start(place)) && sides.any? && sides.all? { |side| pitch(side) - pitch(place) >= HOP }
          }
          .map(&:first)
      end
    end
  end
end
