# typed: strict
# frozen_string_literal: true

module Mertz
  module Scanning
    # Tells which staves are played together. A brace or a bracket says so, as for the two staves of a piano. A singer's
    # staff has none, and is known by its barlines, which are above those of the piano. Without either, each staff is a
    # line of its own, as in music for guitar.
    class Systems
      extend T::Sig

      # A brace has to be this likely, and may start and end this many spaces from where it should.
      BRACE_ODDS = 0.3
      BRACE_LEFT = 6
      BRACE_RIGHT = 3

      # Barlines that are this many spaces from each other are above each other, and most of a staff's have to be.
      ALIGNED = 1.0
      MOST = 0.8

      T::Sig::WithoutRuntime.sig { params(marks: T::Array[Mark], staves: T::Array[Staff]).void }
      def initialize(marks, staves:)
        @braces = T.let(marks.select { |mark| mark.family == "grpSym" && mark.odds >= BRACE_ODDS }, T::Array[Mark])
        @staves = staves
      end

      # The staves of each system, from the top.
      T::Sig::WithoutRuntime.sig { returns(T::Array[T::Array[Staff]]) }
      def call
        joined = joins
        systems = @staves.each_with_index.slice_when { |_, (_, index)| !joined[index - 1] }
        systems.map { |group| group.map(&:first) }.each_with_index do |staves, system|
          staves.each_with_index { |staff, place| staff.system, staff.place = system, place }
        end
      end

      private

      # Whether each staff goes with the next.
      T::Sig::WithoutRuntime.sig { returns(T::Array[T::Boolean]) }
      def joins
        pairs = @staves.each_cons(2).to_a
        braced = pairs.map { |upper, lower| braced?(T.must(upper), T.must(lower)) }
        pairs.each_with_index.map do |(upper, lower), index|
          brace(T.must(upper), T.must(lower)) if braced[index]
          beside = [index.positive? && braced[index - 1], braced[index + 1]].one?
          braced[index] || beside && aligned?(T.must(upper), T.must(lower))
        end
      end

      T::Sig::WithoutRuntime.sig { params(upper: Staff, lower: Staff).void }
      def brace(upper, lower)
        upper.braced = upper.shared = lower.shared = true
      end

      T::Sig::WithoutRuntime.sig { params(upper: Staff, lower: Staff).returns(T::Boolean) }
      def braced?(upper, lower)
        left = [upper.left, lower.left].min
        @braces.any? do |brace|
          box = brace.box
          box.top <= upper.middle +
            upper.space &&
            box.bottom >= lower.middle -
            lower.space &&
            box.right >= left -
            BRACE_LEFT *
            upper.space &&
            box.left <= left +
            BRACE_RIGHT *
            upper.space
        end
      end

      T::Sig::WithoutRuntime.sig { params(upper: Staff, lower: Staff).returns(T::Boolean) }
      def aligned?(upper, lower)
        above, below = lines(upper), lines(lower)
        [[above, below], [below, above]].all? do |ones, others|
          met = ones.count { |line| others.any? { |other| (other - line).abs <= ALIGNED * upper.space } }
          ones.any? && met >= MOST * ones.size
        end
      end

      # Where the bars of a staff end, other than the last.
      T::Sig::WithoutRuntime.sig { params(staff: Staff).returns(T::Array[Float]) }
      def lines(staff) = T.must(staff.bars[0...-1]).map { |bar| bar.box.right }
    end
  end
end
