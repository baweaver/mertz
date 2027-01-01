# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Piano
      # Which tracks of a score belong to which hand, counted from 0. Scores list one hand after the other, with as many
      # voices each, and the right hand lies higher.
      class Hands
        extend T::Sig

        # A singer, and a pianist with two hands.
        WITH_SINGER = 3

        # The share of the notes in a part for one voice that may start while another still sounds.
        MOSTLY_ONE = 0.02

        T::Sig::WithoutRuntime.sig { params(song: Songs::Midi::Song).void }
        def initialize(song)
          @tracks = T.let(song.snapped, T::Array[T::Array[Span]])
          used = @tracks.each_index.reject { |track| T.must(@tracks[track]).empty? }
          raise Error, "a plan needs a score with each hand on its own track" if used.size < 2

          half = (used.size + 1) / 2
          one, other = used.first(half), used.drop(half)
          @right = T.let(height(one) >= height(other) ? one : other, T::Array[Integer])
          @left = T.let(used - @right, T::Array[Integer])
        end

        T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
        attr_reader :right

        T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
        attr_reader :left

        # Where the tune is: with the singer, if there is one, or else in the right hand.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
        def lead
          first = T.must(right.first)
          singer = right.size + left.size >= WITH_SINGER && first < T.must(left.first) && one_voice?(first)
          singer ? [first] : right
        end

        private

        # How high some tracks lie, on average.
        T::Sig::WithoutRuntime.sig { params(tracks: T::Array[Integer]).returns(Float) }
        def height(tracks)
          pitches = tracks.flat_map { |track| T.must(@tracks[track]).map(&:last) }
          pitches.sum.fdiv(pitches.size)
        end

        T::Sig::WithoutRuntime.sig { params(track: Integer).returns(T::Boolean) }
        def one_voice?(track)
          notes = T.must(@tracks[track]).sort
          Common::Neighbors.in(notes).count { |one, other| other.first < one[1] } <= MOSTLY_ONE * notes.size
        end
      end
    end
  end
end
