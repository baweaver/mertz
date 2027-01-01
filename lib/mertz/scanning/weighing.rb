# typed: strict
# frozen_string_literal: true

module Mertz
  module Scanning
    # Turns what a model says into odds.
    module Weighing
      extend T::Sig

      # Numbers of any size into odds that add up to 1.
      T::Sig::WithoutRuntime.sig { params(answers: T::Array[Float]).returns(T::Array[Float]) }
      def self.odds(answers)
        highest = T.must(answers.max)
        shares(answers.map { |answer| Math.exp(answer - highest) })
      end

      # One number into the odds of a yes.
      T::Sig::WithoutRuntime.sig { params(answer: Float).returns(Float) }
      def self.yes(answer) = 1 / (1 + Math.exp(-answer))

      T::Sig::WithoutRuntime.sig { params(weights: T::Array[Float]).returns(T::Array[Float]) }
      def self.shares(weights)
        total = weights.sum
        total.positive? ? weights.map { |weight| weight / total } : weights
      end
    end
  end
end
