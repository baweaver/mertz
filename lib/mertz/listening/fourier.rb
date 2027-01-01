# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    # How much of each frequency is in a stretch of sound.
    #
    # Source
    # - J. Cooley and J. Tukey, "An Algorithm for the Machine Calculation of Complex Fourier Series", 1965.
    #   https://doi.org/10.1090/S0025-5718-1965-0178586-1
    #
    # Method
    # A stretch is taken apart into its even and odd samples, and those again, until nothing is left to take
    # apart. Then the halves are put together, round by round. Since sound has no imaginary part, two stretches can
    # go through at once, one in its place, and be told apart afterwards.
    class Fourier
      extend T::Sig

      Row = T.type_alias { T::Array[Float] }

      # size is a power of two.
      T::Sig::WithoutRuntime.sig { params(size: Integer).void }
      def initialize(size)
        @size = size
        bits = size.bit_length - 1
        @order = T.let(Array.new(size) { |index| index.to_s(2).rjust(bits, "0").reverse.to_i(2) }, T::Array[Integer])
        angles = Array.new(size / 2) { |index| -2 * Math::PI * index / size }
        @cosines = T.let(angles.map { |angle| Math.cos(angle) }, Row)
        @sines = T.let(angles.map { |angle| Math.sin(angle) }, Row)
      end

      # The power of every frequency up to half of the size, in each of two stretches.
      T::Sig::WithoutRuntime.sig { params(one: Row, other: Row).returns([Row, Row]) }
      def powers(one, other)
        real = @order.map { |index| one[index] }
        imaginary = @order.map { |index| other[index] }
        half = 1
        while half < @size
          combine(real, imaginary, half)
          half *= 2
        end

        apart(real, imaginary)
      end

      private

      # One round: pairs of parts that are half as long become one. Every number is there, so nothing is checked.
      T::Sig::WithoutRuntime.sig { params(real: T.untyped, imaginary: T.untyped, half: Integer).void }
      def combine(real, imaginary, half)
        stride = @size / (2 * half)
        half.times { |place| turn(real, imaginary, place, half:, by: place * stride) }
      end

      # The pairs that are turned by the same angle.
      T::Sig::WithoutRuntime.sig {
        params(real: T.untyped, imaginary: T.untyped, place: Integer, half: Integer, by: Integer).void
      }
      def turn(real, imaginary, place, half:, by:)
        cosine, sine = T.unsafe(@cosines)[by], T.unsafe(@sines)[by]
        at = place
        while at < @size
          to = at + half
          across, up = real[to], imaginary[to]
          turned, raised = across * cosine - up * sine, across * sine + up * cosine
          before, under = real[at], imaginary[at]
          real[to], imaginary[to] = before - turned, under - raised
          real[at], imaginary[at] = before + turned, under + raised
          at = to + half
        end
      end

      # What is the same forwards and backwards belongs to the first stretch, and the rest to the second.
      T::Sig::WithoutRuntime.sig { params(real: T.untyped, imaginary: T.untyped).returns([Row, Row]) }
      def apart(real, imaginary)
        found = (0..@size / 2).map do |index|
          back = -index
          across, up = real[index], imaginary[index]
          other, under = real[back], imaginary[back]
          [
            ((across + other) ** 2 + (up - under) ** 2) / 4,
            ((up + under) ** 2 + (other - across) ** 2) / 4
          ]
        end

        [found.map(&:first), found.map(&:last)]
      end
    end
  end
end
