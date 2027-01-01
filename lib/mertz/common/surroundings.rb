# typed: strict
# frozen_string_literal: true

module Mertz
  module Common
    # A list in which every place can see what is around it.
    #
    # Ask it a question, and every place answers for itself, knowing its surroundings. Whether a note is
    # in the wrong octave, or a phrase is unlike the rest, can't be told from the note or the phrase alone.
    # Functional programmers call this a comonad, and asking its extend. The answers are a list of the same
    # shape, so the next question can be about them.
    class Surroundings
      extend T::Sig
      extend T::Generic

      Item = type_member

      # What a place sees: the places of the others around it.
      Near = T.type_alias { T::Array[Integer] }

      # near says which other places are around one.
      T::Sig::WithoutRuntime.sig { params(items: T::Array[Item], near: T::Array[Near]).void }
      def initialize(items, near:)
        @items = items
        @near = near
      end

      # The places within some distance on a line, such as time, that near lets through. at says where each is, in order.
      T::Sig::WithoutRuntime.sig do
        type_parameters(:Any)
          .params(
            items: T::Array[T.type_parameter(:Any)],
            at: T::Array[Integer],
            within: Integer,
            near: T.proc.params(one: T.type_parameter(:Any), other: T.type_parameter(:Any)).returns(T::Boolean)
          )
          .returns(Surroundings[T.type_parameter(:Any)])
      end
      def self.along(items, at:, within:, &near)
        first, last = 0, 0
        found = items.each_with_index.map do |item, index|
          here = at.fetch(index)
          first += 1 while at.fetch(first) < here - within
          last += 1 while last < at.size && at.fetch(last) <= here + within
          (first...last).select { |other| other != index && near.call(item, items.fetch(other)) }
        end

        new(items, near: found)
      end

      T::Sig::WithoutRuntime.sig { returns(T::Array[Item]) }
      attr_reader :items

      # The places around one.
      T::Sig::WithoutRuntime.sig { params(index: Integer).returns(Near) }
      def around(index) = @near.fetch(index)

      # What every place answers, given itself, and where the others are that it sees.
      T::Sig::WithoutRuntime.sig do
        type_parameters(:Answer)
          .params(
            question: T.proc.params(item: Item, near: Near, index: Integer).returns(T.type_parameter(:Answer))
          )
          .returns(T::Array[T.type_parameter(:Answer)])
      end
      def ask(&question)
        @items.each_with_index.map { |item, index| question.call(item, @near.fetch(index), index) }
      end
    end
  end
end
