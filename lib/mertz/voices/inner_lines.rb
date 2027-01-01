# typed: strict
# frozen_string_literal: true

module Mertz
  module Voices
    # The voices between the tune and the bass, such as the second violin and the viola of an
    # orchestra. LeadVoice finds them one after another: what is left without the tune and the bass
    # has a line that leads it, and what is left without that has the next.
    #
    # In the string parts of Grieg's Holberg Suite, 86 in 100 of the steps in such lines stay with one
    # instrument. Lines by height, from the top down, have 73.
    class InnerLines
      extend T::Sig

      # What each note is worth more than in a tune. An inner voice has fewer rests of its own.
      EAGER = 2.0

      # Names of notes that belong to a line, by the tick at which they start.
      Names = T.type_alias { T::Hash[Integer, T::Array[Integer]] }

      # notes are everything but the tune, in order of time.
      T::Sig::WithoutRuntime.sig {
        params(notes: T::Array[Span], count: Integer, measures: T::Array[Songs::Measure]).void
      }
      def initialize(notes, count:, measures:)
        @measures = measures
        @notes = notes
        @count = count
      end

      # The most important first.
      T::Sig::WithoutRuntime.sig { returns(T::Array[T::Array[Span]]) }
      def call
        left = @notes - bass
        lines = T.let([], T::Array[T::Array[Span]])
        @count.times do
          break if left.empty?

          line = LeadVoice.new(left, measures: @measures, bonus: Array.new(left.size, EAGER)).call
          lines << line
          left -= line
        end

        lines
      end

      T::Sig::WithoutRuntime.sig { returns(Names) }
      def names
        call.flatten(1).group_by(&:first).transform_values { |notes| notes.map { |_, _, pitch| pitch % OCTAVE } }
      end

      # The lowest at each moment, unless a lower one still sounds.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Span]) }
      def bass
        sounding = T.let([], T::Array[Span])
        @notes.chunk_while { |one, other| one.first == other.first }.filter_map do |struck|
          low = T.must(struck.min_by(&:last))
          sounding.select! { |_, stop, _| stop > low.first }
          under = sounding.any? { |_, _, pitch| pitch < low.last }
          sounding.concat(struck)
          low unless under
        end
      end

    end
  end
end
