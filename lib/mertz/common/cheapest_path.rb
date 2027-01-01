# typed: strict
# frozen_string_literal: true

module Mertz
  module Common
    # Picks one option at each step so that the whole path costs least. Inner
    # voices, bass lines and blends are chosen this way. The price may look at the last option, and no further back, or
    # another path could be cheaper. Fingerings have a search of their own, in Guitar::Solver.
    module CheapestPath
      extend T::Sig

      module_function

      # The block prices adding an option to the path so far, which is empty at the
      # first step. Returns the total and the options chosen.
      T::Sig::WithoutRuntime.sig do
        type_parameters(:Option)
          .params(
            steps: T::Array[T::Array[T.type_parameter(:Option)]],
            price: T
              .proc
              .params(path: T::Array[T.type_parameter(:Option)], option: T.type_parameter(:Option))
              .returns(Numeric)
          )
          .returns([Numeric, T::Array[T.type_parameter(:Option)]])
      end
      def find(steps, &price)
        paths = T.let([[0.0, []]], T::Array[[T.untyped, T::Array[T.type_parameter(:Option)]]])
        steps.each do |options|
          paths = options.map do |option|
            total, path = T.must(
              paths
                .map { |cost, path|
                  [cost + price.call(path, option), path]
                }
                .min_by(&:first)
            )
            [total, path + [option]]
          end
        end

        T.must(paths.min_by(&:first))
      end
    end
  end
end
