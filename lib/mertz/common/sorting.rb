# typed: strict
# frozen_string_literal: true

module Mertz
  module Common
    # Ruby's sort_by may reorder ties. Fingerings often tie, so here ties keep their order.
    module Sorting
      extend T::Sig

      T::Sig::WithoutRuntime.sig do
        type_parameters(:Item)
          .params(
            items: T::Array[T.type_parameter(:Item)],
            cost: T.proc.params(item: T.type_parameter(:Item)).returns(T.untyped)
          )
          .returns(T::Array[T.type_parameter(:Item)])
      end
      def self.stable_sort_by(items, &cost)
        items.each_with_index.sort_by { |item, index| [cost.call(item), index] }.map(&:first)
      end
    end
  end
end
