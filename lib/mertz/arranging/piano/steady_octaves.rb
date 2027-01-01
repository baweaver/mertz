# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Piano
      # Which octave each stretch of a plan gets, so that the tune isn't torn where only the tempo or the loudness
      # changes.
      #
      # A stretch would like the octave that suits it by itself, and pays for each moment in another. The tune pays where
      # it changes octave: most in the middle of a phrase, less where it breathes, and nothing where the texture changes.
      # So a ritardando goes along with what is around it, and a long passage that lies too high still comes down.
      class SteadyOctaves
        extend T::Sig

        # moments is how many the right hand has in it. octave suits it by itself. new_texture says whether it is written
        # in another way than the part before it.
        class Part < T::Struct
          const :start, Integer
          const :moments, Integer
          const :octave, Integer
          const :new_texture, T::Boolean
        end

        # What a change of one octave costs where the tune breathes and elsewhere, in moments that lie in another octave
        # than suits them. One is three times the other, as in Solo::Octaves. In drafts for 453 pieces the octave changed
        # at 1109 places where only the tempo or the loudness does. With these it's 113, and 162 or 58 with 12 and 24 or
        # 32 and 96.
        AT_REST = 16
        ANYWHERE = 48

        # What it costs, and the octave of each stretch so far.
        Path = T.type_alias { [Integer, T::Array[Integer]] }

        # The ticks where a phrase of the tune starts.
        T::Sig::WithoutRuntime.sig { returns(T::Set[Integer]) }
        attr_reader :breaths

        # notes are those of the right hand.
        T::Sig::WithoutRuntime.sig { params(notes: T::Array[Span], measures: T::Array[Songs::Measure]).void }
        def initialize(notes, measures:)
          tops = notes.group_by(&:first).map { |_, struck| T.must(struck.max_by(&:last)) }.sort
          @tune = T.let(
            tops.zip(tops.drop(1)).map { |(start, stop, pitch), following|
              [start, [stop, following&.first || stop].min, pitch]
            },
            T::Array[Span]
          )
          @breaths = T.let(Voices::Breaths.new(@tune, measures:).starts.to_set, T::Set[Integer])
        end

        # The cheapest way through all of them.
        T::Sig::WithoutRuntime.sig { params(parts: T::Array[Part]).returns(T::Array[Integer]) }
        def call(parts)
          low, high = parts.map(&:octave).minmax
          # From the highest, which wins between equals.
          choices = (T.must(low)..T.must(high)).to_a.reverse
          paths = T.let(choices.to_h { |octave| [octave, [0, []]] }, T::Hash[Integer, Path])
          parts.each_with_index do |part, index|
            toll = index.zero? ? 0 : toll_at(part)
            paths = choices.to_h { |octave| [octave, extended(paths, to: octave, part:, toll:)] }
          end

          T.must(paths.values.min_by(&:first)).last
        end

        private

        T::Sig::WithoutRuntime.sig {
          params(paths: T::Hash[Integer, Path], to: Integer, part: Part, toll: Integer).returns(Path)
        }
        def extended(paths, to:, part:, toll:)
          before, (cost, octaves) = T.must(paths.min_by { |from, (cost, _)| cost + toll * (from - to).abs })
          away = part.moments * (part.octave - to).abs
          [cost + toll * (before - to).abs + away, [*octaves, to]]
        end

        T::Sig::WithoutRuntime.sig { params(part: Part).returns(Integer) }
        def toll_at(part)
          return 0 if part.new_texture

          first = @tune.bsearch { |start, _, _| start >= part.start }&.first
          first.nil? || @breaths.include?(first) ? AT_REST : ANYWHERE
        end
      end
    end
  end
end
