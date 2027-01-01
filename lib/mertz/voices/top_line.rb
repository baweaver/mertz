# typed: strict
# frozen_string_literal: true

module Mertz
  module Voices
    # How well a tab carries the top line of a pianist's right hand, which is where most people hear the tune.
    # Where that hand only runs on above a tune, the line is what the other one sings.
    #
    # A line is gone where its notes are, and it is torn where it goes on in another octave. Both sound like a mistake,
    # however easy the tab is to play. Where it sank two octaves it is lost among its own basses.
    class TopLine
      extend T::Sig

      # In ticks: how far a note may be from where it was written. A chord that is rolled out comes together.
      NEAR = T.let(BEAT / 8, Integer)

      # So many notes of the line may still sound under one that comes later.
      LOOK_BACK = 8

      # So many octaves down, a note is sunk if it could have been an octave higher and still lie below the fifteenth
      # fret. A line that was written high up may come down as far.
      SUNK = -2
      HIGHEST = T.let(Guitar::HIGH_E + Guitar::Hand::LAST_EASY_FRET, Integer)

      # Where a note of the line went: how many octaves up, and its pitch there.
      Place = T.type_alias { [Integer, Integer] }

      # tracks are those of the right hand, and over is what runs on above a tune, as TuneBelow has it.
      T::Sig::WithoutRuntime.sig {
        params(song: Songs::Midi::Song, tracks: T::Array[Integer], over: T::Set[Strike]).void
      }
      def initialize(song, tracks:, over: Set.new)
        right, left = song.snapped.each_with_index.partition { |_, track| tracks.include?(track) }.map { |hand|
          hand.flat_map(&:first)
        }
        singing = T.must(right).reject { |start, _, pitch| over.include?([start, pitch]) }
        @notes = T.let([*singing, *under(T.must(left), over:)].sort, T::Array[Span])
      end

      # The share of the line that a tab has in the octave of the note before it, from 0 to 1.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(Float) }
      def carried(tab)
        return 1.0 if line.empty?

        places = places_in(tab)
        torn = Common::Neighbors.in(places).count { |one, other| one.first != other.first }
        (places.size - torn).fdiv(line.size)
      end

      # The share of what a tab has of the line that sank, from 0 to 1.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(Float) }
      def sunk(tab)
        places = places_in(tab)
        return 0.0 if places.empty?

        places.count { |octaves, pitch| octaves <= SUNK && pitch + OCTAVE <= HIGHEST }.fdiv(places.size)
      end

      # How many octaves the line lies lower than it was written, on average, or 0 if it doesn't.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(Float) }
      def depth(tab)
        places = places_in(tab)
        places.empty? ? 0.0 : [-places.sum(&:first).fdiv(places.size), 0.0].max
      end

      private

      # The notes of the other hand that start while a figure runs on.
      T::Sig::WithoutRuntime.sig { params(notes: T::Array[Span], over: T::Set[Strike]).returns(T::Array[Span]) }
      def under(notes, over:)
        running = over.map(&:first).uniq.sort
        notes.select { |start, _, _| running.bsearch { |tick| tick >= start }&.then { |tick| tick < start + BEAT } }
      end

      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T::Array[Place]) }
      def places_in(tab)
        heard = tab.steps.to_h { |step| [step.tick, step.shape.pitches] }
        line.filter_map { |tick, pitch| place_of(pitch + tab.result.transpose, among: near(heard, tick:)) }
      end

      # The highest notes, but for those that come under a higher one that still sounds.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Strike]) }
      def line
        @line ||= T.let(
          begin
            sounding = T.let([], T::Array[Span])
            tops = @notes.group_by(&:first).map { |_, struck| T.must(struck.max_by(&:last)) }
            tops.each { |top| sounding << top if above?(top, sounding:) }
            sounding.map { |start, _, pitch| [start, pitch] }
          end,
          T.nilable(T::Array[Strike])
        )
      end

      T::Sig::WithoutRuntime.sig { params(note: Span, sounding: T::Array[Span]).returns(T::Boolean) }
      def above?(note, sounding:)
        start, _, pitch = note
        sounding.last(LOOK_BACK).none? { |_, stop, other| other > pitch && stop > start + NEAR }
      end

      # What a tab strikes at a tick, or closest to it.
      T::Sig::WithoutRuntime.sig {
        params(heard: T::Hash[Integer, T::Array[Integer]], tick: Integer).returns(T::Array[Integer])
      }
      def near(heard, tick:)
        (0..NEAR).each do |away|
          struck = heard[tick - away] || heard[tick + away]
          return struck if struck
        end

        []
      end

      # Nil if the note isn't there.
      T::Sig::WithoutRuntime.sig { params(pitch: Integer, among: T::Array[Integer]).returns(T.nilable(Place)) }
      def place_of(pitch, among:)
        found = among.select { |other| ((other - pitch) % OCTAVE).zero? }.max
        [(found - pitch) / OCTAVE, found] if found
      end
    end
  end
end
