# typed: strict
# frozen_string_literal: true

module Mertz
  module Voices
    # A note that is struck between all the others, as the open B string is in Asturias. Every second
    # note is the same one, and the notes between are the tune, or run into it. A guitarist plays the tune
    # with the thumb and lets the fingers repeat the open string above it, so the note belongs where it was
    # written, and not under the tune.
    module Pedals
      extend T::Sig

      # In ticks: how far apart the quick notes may be.
      QUICK = T.let(EIGHTH, Integer)

      # A moment, and the pitches that start there.
      Moment = T.type_alias { [Integer, T::Array[Integer]] }

      # How often in a row it comes between the others.
      FEWEST = 4

      # How many different notes it comes between, or it would be a trill.
      MOVING = 3

      T::Sig::WithoutRuntime.sig { params(notes: T::Array[Span]).returns(T::Set[Strike]) }
      def self.in(notes)
        moments = notes.group_by(&:first).transform_values { |same| same.map(&:last).uniq }.sort
        steady(moments).flat_map { |run| [0, 1].flat_map { |from| every_second(run, from:) } }.to_set
      end

      # Runs of moments that are the same short time apart.
      T::Sig::WithoutRuntime.sig do
        params(moments: T::Array[Moment]).returns(
          T::Array[T::Array[Moment]]
        )
      end
      def self.steady(moments)
        gaps = Common::Neighbors.in(moments).map { |(one, _), (other, _)| other - one }
        runs = T.let([], T::Array[T::Array[Moment]])
        moments.each_with_index do |moment, index|
          gap, before = gaps[index - 1], gaps[index - 2]
          joins = index.positive? && T.must(gap) <= QUICK && (runs.last&.one? || gap == before)
          joins ? T.must(runs.last) << moment : runs << [moment]
        end

        runs
      end

      # The strikes of one note that is alone at every second moment.
      T::Sig::WithoutRuntime.sig { params(run: T::Array[Moment], from: Integer).returns(T::Array[Strike]) }
      def self.every_second(run, from:)
        places = (from...run.size).step(2).to_a
        same = places.slice_when { |one, other| at(run, one).last != at(run, other).last }
        same.select { |some| pedal?(run, some) }.flat_map { |some|
          some.map { |place| at(run, place) }.map { |tick, pitches| [tick, pitches.first] }
        }
      end

      T::Sig::WithoutRuntime.sig { params(run: T::Array[Moment], place: Integer).returns(Moment) }
      def self.at(run, place) = T.must(run[place])

      T::Sig::WithoutRuntime.sig { params(run: T::Array[Moment], places: T::Array[Integer]).returns(T::Boolean) }
      def self.pedal?(run, places)
        first, last = T.must(places.first), T.must(places.last)
        return false if places.size < FEWEST || at(run, first).last.size > 1

        between = (first..last).to_a - places
        between.flat_map { |place| at(run, place).last }.uniq.size >= MOVING
      end

      private_class_method :steady, :every_second, :at, :pedal?
    end
  end
end
