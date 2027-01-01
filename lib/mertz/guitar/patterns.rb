# typed: strict
# frozen_string_literal: true

module Mertz
  module Guitar
    # Patterns that a hand knows how to play without thinking about each note: arpeggios, where
    # one grip covers many notes, and scales that run straight on.
    module Patterns
      extend T::Sig

      # What the ring, middle and index fingers repeat in a group of tremolo, and the most
      # seconds between two strokes.
      REPEATS = 3
      QUICK = T.let(1 / 6r, Rational)

      # Pitch, string, fret.
      Place = T.type_alias { [Integer, Integer, Integer] }

      # The least moments in a row that make an arpeggio.
      ARPEGGIO = 3

      # The semitones from one note of a scale to the next.
      STEP = T.let(1..2, T::Range[Integer])

      # Moments in a row that one grip covers.
      T::Sig::WithoutRuntime.sig { params(steps: T::Array[Step]).returns(T::Array[T::Array[Step]]) }
      def self.grips(steps)
        held = T.let({}, T::Hash[Integer, Place])
        runs = T.let([], T::Array[T::Array[Step]])
        steps.each do |step|
          places = step.shape.places.to_h { |place| [place[1], place] }
          run = runs.last
          if run && covers?(held, places)
            held = held.merge(places)
            run << step
          else
            held = places
            runs << [step]
          end
        end

        runs
      end

      # Whether a hand can hold both at once, going by string.
      T::Sig::WithoutRuntime.sig do
        params(held: T::Hash[Integer, Place], places: T::Hash[Integer, Place])
          .returns(T::Boolean)
      end
      def self.covers?(held, places)
        return false if places.any? { |string, place| held.fetch(string, place) != place }

        !Hand.yardstick.finger(held.merge(places).values.sort).nil?
      end

      # The moments where a scale runs on: from the third note that goes by step the same way.
      T::Sig::WithoutRuntime.sig { params(steps: T::Array[Step]).returns(T::Array[Step]) }
      def self.scales(steps)
        steps.each_cons(3).filter_map do |three|
          pitches = three.map { |step| step.shape.pitches }
          three.last if pitches.all?(&:one?) && running?(pitches.flatten)
        end
      end

      T::Sig::WithoutRuntime.sig { params(pitches: T::Array[Integer]).returns(T::Boolean) }
      def self.running?(pitches)
        moves = Common::Neighbors.in(pitches).map { |one, following| following - one }
        moves.all? { |move| STEP.cover?(move) } || moves.all? { |move| STEP.cover?(-move) }
      end

      # Groups of tremolo, p-a-m-i: a note for the thumb, and then three quick ones on a higher
      # string that stay the same.
      T::Sig::WithoutRuntime.sig {
        params(steps: T::Array[Step], clock: Songs::Clock).returns(T::Array[T::Array[Step]])
      }
      def self.tremolo(steps, clock:)
        runs = steps.chunk_while { |one, following| one.shape.places == following.shape.places }.to_a
        groups = Common::Neighbors.in(runs).filter_map { |before, run|
          [before.last, *run].compact if run.size == REPEATS
        }
        groups.select do |group|
          rising?(group) && Common::Neighbors.in(group).all? { |one, following| quick?(one, following, clock:) }
        end
      end

      # Whether single notes follow one on a lower string.
      T::Sig::WithoutRuntime.sig { params(group: T::Array[Step]).returns(T::Boolean) }
      def self.rising?(group)
        strings = group.map { |step| step.shape.strings }
        strings.all?(&:one?) && T.must(strings.flatten.first) < T.must(strings.flatten.last)
      end

      T::Sig::WithoutRuntime.sig { params(one: Step, following: Step, clock: Songs::Clock).returns(T::Boolean) }
      def self.quick?(one, following, clock:)
        clock.seconds_at(following.tick) - clock.seconds_at(one.tick) <= QUICK
      end

      # The moments that just go on with an arpeggio or a scale.
      T::Sig::WithoutRuntime.sig { params(steps: T::Array[Step]).returns(T::Set[Step]) }
      def self.flowing(steps)
        arpeggios = grips(steps).select { |run| run.size >= ARPEGGIO }
        found = T.let(Set.new.compare_by_identity, T::Set[Step])
        found.merge(arpeggios.flat_map { |run| run.drop(1) }).merge(scales(steps))
      end
    end
  end
end
