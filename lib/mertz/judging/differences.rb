# typed: strict
# frozen_string_literal: true

module Mertz
  module Judging
    # Finds where two versions of a line of notes disagree. It lines up the longest run
    # they share, then does the same with what is left on either side of it (Ratcliff and
    # Obershelp's method).
    # https://en.wikipedia.org/wiki/Gestalt_pattern_matching
    class Differences
      extend T::Sig

      # The places in each version that take each other's place.
      Gap = T.type_alias { [T::Range[Integer], T::Range[Integer]] }

      # The longest run that both versions share within a gap.
      class Run < T::Struct
        const :ours, Integer
        const :theirs, Integer
        const :length, Integer
      end

      T::Sig::WithoutRuntime.sig { params(ours: T::Array[Integer], theirs: T::Array[Integer]).returns(T::Array[Gap]) }
      def self.between(ours, theirs)
        new(ours, theirs).in_gap(0...ours.size, 0...theirs.size)
      end

      T::Sig::WithoutRuntime.sig { params(ours: T::Array[Integer], theirs: T::Array[Integer]).void }
      def initialize(ours, theirs)
        @ours = ours
        @places = T.let(
          theirs.each_index.group_by { |index| T.must(theirs[index]) },
          T::Hash[Integer, T::Array[Integer]]
        )
      end

      T::Sig::WithoutRuntime.sig { params(ours: T::Range[Integer], theirs: T::Range[Integer]).returns(T::Array[Gap]) }
      def in_gap(ours, theirs)
        return [] if ours.none? || theirs.none?

        run = longest_run(ours, theirs)
        return [[ours, theirs]] unless run

        before = in_gap(ours.begin...run.ours, theirs.begin...run.theirs)
        after = in_gap(run.ours + run.length...ours.end, run.theirs + run.length...theirs.end)
        before + after
      end

      private

      # The earliest of the longest.
      T::Sig::WithoutRuntime.sig do
        params(ours: T::Range[Integer], theirs: T::Range[Integer]).returns(T.nilable(Run))
      end
      def longest_run(ours, theirs)
        best = T.let(nil, T.nilable(Run))

        # Place in the other version => how long the run that ends there is.
        lengths = T.let({}, T::Hash[Integer, Integer])
        ours.each do |index|
          places = @places.fetch(T.must(@ours[index]), []).select { |place| theirs.cover?(place) }
          lengths = places.to_h { |place| [place, lengths.fetch(place - 1, 0) + 1] }
          lengths.each do |place, length|
            next if best && length <= best.length

            best = Run.new(ours: index - length + 1, theirs: place - length + 1, length:)
          end
        end

        best
      end
    end
  end
end
