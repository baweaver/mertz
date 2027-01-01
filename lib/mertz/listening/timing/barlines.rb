# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Timing
      # Follows the barlines through a section. A player lingers or hurries, and then the pulse counts
      # a step too many or too few. If every measure had the same number of steps, all of them would be
      # off by one from there on. So a measure may be a step longer or shorter, if what stands out says
      # so clearly enough.
      class Barlines
        extend T::Sig

        # A measure: where it starts, and for each of its steps which one it is as written. A step too
        # many comes twice, and one too few is left out.
        class Bar < T::Struct
          extend T::Sig

          const :from, Integer
          const :places, T::Array[Integer]

          T::Sig::WithoutRuntime.sig { returns(Integer) }
          def size = places.size
        end

        # What a step too many or too few costs, in the spreads that accents are measured in. Between 4
        # and 8 the songs that it was tried on come out the same.
        SLIP = 6.0

        # What the other beats count for beside the first.
        BEATS = 0.5

        # The score up to a barline, and the one before it.
        Way = T.type_alias { [Float, T.nilable(Integer)] }

        # accents say how much every step sounds like a beginning.
        T::Sig::WithoutRuntime.sig { params(accents: T::Array[Float], meter: Meter).void }
        def initialize(accents, meter:)
          @accents = accents
          @steps = T.let(meter.steps, Integer)
          @beats = T.let((0...meter.steps).step(meter.beat).to_a, T::Array[Integer])
        end

        # Every measure, and what is left of one at the start and at the end.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Bar]) }
        def call
          edges = [0, *starts, @accents.size].uniq
          edges.each_cons(2).map { |from, to| bar(T.must(from), size: T.must(to) - T.must(from)) }
        end

        # The steps on which whole measures start.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
        def starts
          @starts ||= T.let(
            begin
              ways = best_ways
              last = ([@accents.size - @steps, 0].max...@accents.size).max_by { |at| T.must(ways[at]).first }
              back(ways, from: last)
            end,
            T.nilable(T::Array[Integer])
          )
        end

        private

        T::Sig::WithoutRuntime.sig { params(ways: T::Array[Way], from: T.nilable(Integer)).returns(T::Array[Integer]) }
        def back(ways, from:)
          line = T.let([], T::Array[Integer])
          at = T.let(from, T.nilable(Integer))
          while at
            line.unshift(at)
            at = T.must(ways[at]).last
          end

          line
        end

        # The best way to have a barline on each step.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Way]) }
        def best_ways
          ways = T.let([], T::Array[Way])
          @accents.each_index do |at|
            before = T.let([], T::Array[Way])
            [-1, 0, 1].each { |slip|
              from = at - @steps - slip
              before << [T.must(ways[from]).first - SLIP * slip.abs, from] if from >= 0
            }
            # The first barline is somewhere in the first measure.
            before << [0.0, nil] if at < @steps
            total, from = T.must(before.max_by(&:first))
            ways << [total + strength(at), from]
          end

          ways
        end

        # How much a measure that starts there stands out.
        T::Sig::WithoutRuntime.sig { params(at: Integer).returns(Float) }
        def strength(at)
          others = @beats.drop(1).filter_map { |beat| @accents[at + beat] }
          T.must(@accents[at]) + (others.empty? ? 0.0 : BEATS * others.sum(0.0) / others.size)
        end

        # The step that slipped is where the beats after it stand out the most.
        T::Sig::WithoutRuntime.sig { params(from: Integer, size: Integer).returns(Bar) }
        def bar(from, size:)
          whole = (0...size).to_a
          slip = size - @steps
          return Bar.new(from:, places: whole) unless slip.abs == 1

          tried = (1...size).map { |at| whole.map { |step| step < at ? step : step - slip } }
          places = T.must(
            tried.max_by { |list|
              @beats.sum(0.0) { |beat| list.index(beat)&.then { |at| @accents[from + at] } || 0.0 }
            }
          )
          Bar.new(from:, places:)
        end
      end
    end
  end
end
