# typed: strict
# frozen_string_literal: true

module Mertz
  module Common
    # Chooses the few options that everybody can do with, such as the rhythms that a piece is made of.
    #
    # An option costs something to have, and everybody pays for how badly the best one suits them. What
    # is cheapest altogether is the shortest account of them, which is the principle of minimum
    # description length: https://en.wikipedia.org/wiki/Minimum_description_length
    # It goes one at a time, by what saves the most.
    module ShortestList
      extend T::Sig
      extend T::Generic

      # prices has what everybody pays for each option, and without what they pay as long as there is none.
      T::Sig::WithoutRuntime.sig do
        type_parameters(:Option)
          .params(
            prices: T::Hash[T.type_parameter(:Option), T::Array[Float]],
            without: T::Array[Float],
            cost: Float
          )
          .returns(T::Array[T.type_parameter(:Option)])
      end
      def self.of(prices, without:, cost:)
        paid, left, chosen = without, prices.dup, []
        until left.empty?
          best, theirs = left.each_with_index.max_by { |(_, list), at| [saving(list, paid:), -at] }&.first
          break if theirs.nil? || (chosen.any? && saving(theirs, paid:) <= cost)

          chosen << T.must(best)
          left.delete(T.must(best))
          paid = paid.zip(theirs).map { |now, new| [now, new.to_f].min }
        end

        chosen
      end

      T::Sig::WithoutRuntime.sig { params(prices: T::Array[Float], paid: T::Array[Float]).returns(Float) }
      def self.saving(prices, paid:) = paid.zip(prices).sum(0.0) { |now, new| [now - new.to_f, 0.0].max }
    end
  end
end
