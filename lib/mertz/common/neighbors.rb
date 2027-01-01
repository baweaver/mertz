# typed: strict
# frozen_string_literal: true

module Mertz
  module Common
    # Walks through a list two at a time, as in 1 2, 2 3, 3 4.
    module Neighbors
      extend T::Sig

      # Sorbet can't see that each_cons(2) always gives two, so this says it once.
      T::Sig::WithoutRuntime.sig do
        type_parameters(:Item)
          .params(items: T::Array[T.type_parameter(:Item)])
          .returns(T::Array[[T.type_parameter(:Item), T.type_parameter(:Item)]])
      end
      def self.in(items) = T.unsafe(items.each_cons(2).to_a)
    end
  end
end
