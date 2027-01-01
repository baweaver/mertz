# typed: strict
# frozen_string_literal: true

module Mertz
  module Common
    # The few sums that several measurements share.
    module Statistics
      extend T::Sig

      # Moves the average to 0 and the usual distance from it to 1.
      T::Sig::WithoutRuntime.sig { params(list: T::Array[Float]).returns(T::Array[Float]) }
      def self.standard(list)
        return [] if list.empty?

        mean = list.sum(0.0) / list.size
        spread = Math.sqrt(list.sum(0.0) { |value| (value - mean) ** 2 } / list.size)
        list.map { |value| spread.zero? ? 0.0 : (value - mean) / spread }
      end
    end
  end
end
