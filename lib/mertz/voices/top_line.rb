# typed: strict
# frozen_string_literal: true

module Mertz
  module Voices
    # How well a tab carries the top line of a pianist's right hand, which is where most people hear the tune.
    #
    # A line is gone where its notes are, and it is torn where it goes on in another octave. Both sound like a mistake,
    # however easy the tab is to play.
    class TopLine
      extend T::Sig

      # In ticks: how far a note may be from where it was written. A chord that is rolled out comes together.
      NEAR = T.let(BEAT / 8, Integer)

      # So many notes of the line may still sound under one that comes later.
      LOOK_BACK = 8

      # tracks are those of the right hand.
      sig { params(song: Songs::Midi::Song, tracks: T::Array[Integer]).void }
      def initialize(song, tracks:)
        snapped = song.snapped
        @notes = T.let(tracks.flat_map { |track| T.must(snapped[track]) }.sort, T::Array[Span])
      end

      # The share of the line that a tab has in the octave of the note before it, from 0 to 1.
      sig { params(tab: Tabs::Tab).returns(Float) }
      def carried(tab)
        return 1.0 if line.empty?

        heard = tab.steps.to_h { |step| [step.tick, step.shape.pitches] }
        octaves = line.filter_map { |tick, pitch| octave_of(pitch + tab.result.transpose, among: near(heard, tick:)) }
        torn = Common::Neighbors.in(octaves).count { |one, other| one != other }
        (octaves.size - torn).fdiv(line.size)
      end

      private

      # The highest notes, but for those that come under a higher one that still sounds.
      sig { returns(T::Array[Strike]) }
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

      sig { params(note: Span, sounding: T::Array[Span]).returns(T::Boolean) }
      def above?(note, sounding:)
        start, _, pitch = note
        sounding.last(LOOK_BACK).none? { |_, stop, other| other > pitch && stop > start + NEAR }
      end

      # What a tab strikes at a tick, or closest to it.
      sig { params(heard: T::Hash[Integer, T::Array[Integer]], tick: Integer).returns(T::Array[Integer]) }
      def near(heard, tick:)
        (0..NEAR).each do |away|
          struck = heard[tick - away] || heard[tick + away]
          return struck if struck
        end

        []
      end

      # How many octaves up a note went, or nil if it isn't there.
      sig { params(pitch: Integer, among: T::Array[Integer]).returns(T.nilable(Integer)) }
      def octave_of(pitch, among:)
        found = among.select { |other| ((other - pitch) % OCTAVE).zero? }.max
        (found - pitch) / OCTAVE if found
      end
    end
  end
end
