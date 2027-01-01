# typed: strict
# frozen_string_literal: true

module Mertz
  module Common
    # Two values are equal when they are the same kind of thing with the same
    # contents. T::Struct compares by identity, so small values such as Pitch
    # include this and say what they are made of.
    module Value
      extend T::Sig
      include Kernel
      extend T::Helpers

      abstract!

      sig { abstract.returns(T::Array[T.untyped]) }
      def contents
      end

      T::Sig::WithoutRuntime.sig { params(other: T.untyped).returns(T::Boolean) }
      def ==(other) = other.instance_of?(self.class) && contents.eql?(other.contents)

      T::Sig::WithoutRuntime.sig { params(other: T.untyped).returns(T::Boolean) }
      def eql?(other) = self == other

      T::Sig::WithoutRuntime.sig { returns(Integer) }
      def hash = contents.hash
    end
  end
end
