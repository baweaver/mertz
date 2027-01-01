# typed: strict
# frozen_string_literal: true

module Mertz
  module Scanning
    # Finds the meter that a piece begins with. A page may not print one, or the model may not be sure of it, and then
    # the meter in which the notes of the first bars add up is the likeliest.
    class Meter
      extend T::Sig

      # A meter that the model is this sure of is the one.
      SURE = 0.9

      # Lengths of a bar to try, and bars to try them on.
      LENGTHS = 5
      BARS = 12

      # One bar that was misread can't count for more than this against a meter.
      WORST = T.let(Math.log(0.01), Float)
      LEAST = 1e-9

      # odds are what the model says at the first bar, for each meter of the vocabulary.
      T::Sig::WithoutRuntime.sig { params(odds: T::Array[Float]).void }
      def initialize(odds)
        known = Vocabulary::METERS.zip(odds).select(&:first)
        total = known.sum { |_, one| one.to_f }
        @odds = T.let(
          known.to_h { |meter, one| [T.must(meter), one.to_f / [total, LEAST].max] },
          T::Hash[T::Array[Integer], Float]
        )
      end

      T::Sig::WithoutRuntime.sig { params(bars: T::Array[Voices]).returns(T::Array[Integer]) }
      def call(bars)
        likeliest, surest = T.must(@odds.max_by(&:last))
        return likeliest if surest >= SURE

        tried = @odds.sort_by { |_, odds| -odds }.map(&:first).uniq { |meter| length(meter) }.first(LENGTHS)
        fits = tried.to_h { |meter| [length(meter), bars.first(BARS).flat_map { |bar| bar.fit(length(meter)) }] }
        totals = compared(fits)
        T
          .must(
            @odds.select { |meter, _| totals.key?(length(meter)) }.max_by { |meter, odds|
              score(meter, odds:, totals:)
            }
          )
          .first
      end

      private

      T::Sig::WithoutRuntime.sig { params(meter: T::Array[Integer]).returns(Rational) }
      def length(meter) = Rational(4 * T.must(meter.first), T.must(meter.last))

      T::Sig::WithoutRuntime.sig {
        params(meter: T::Array[Integer], odds: Float, totals: T::Hash[Rational, Float]).returns(Float)
      }
      def score(meter, odds:, totals:) = Math.log([odds, LEAST].max) + totals.fetch(length(meter))

      # How much worse each length is than the best one, bar by bar.
      T::Sig::WithoutRuntime.sig { params(fits: T::Hash[Rational, T::Array[Float]]).returns(T::Hash[Rational, Float]) }
      def compared(fits)
        best = fits.values.transpose.map(&:max)
        fits.transform_values { |fit| fit.zip(best).sum(0.0) { |one, other| [one - T.must(other), WORST].max } }
      end
    end
  end
end
