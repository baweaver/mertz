# typed: strict
# frozen_string_literal: true

module Mertz
  module Judging
    module Heuristics
      # A piece measure by measure, for those who compare measures.
      class Bars
        extend T::Sig

        # Ticks from the barline, the length and the pitch.
        Sound = T.type_alias { [Integer, Integer, Integer] }

        class Bar < T::Struct
          extend T::Sig

          const :length, Integer
          const :notes, T::Array[Sound]
          const :tune, T::Array[Sound]
        end

        T::Sig::WithoutRuntime.sig { params(moments: Oddities::Moments).void }
        def initialize(moments)
          @moments = moments
          @all = T.let(
            moments.group_by { |one| one.measure.number }.values.map { |inside| bar(inside) },
            T::Array[Bar]
          )
        end

        T::Sig::WithoutRuntime.sig { returns(T::Array[Bar]) }
        attr_reader :all

        T::Sig::WithoutRuntime.sig { returns(Integer) }
        def size = @all.size

        # Seconds in a measure, on average.
        T::Sig::WithoutRuntime.sig { returns(Float) }
        def seconds = T.must(@moments.last).seconds / size

        # The tune as [tick, pitch].
        T::Sig::WithoutRuntime.sig { returns(T::Array[[Integer, Integer]]) }
        def tune
          @tune ||= T.let(
            @moments.filter_map { |one| one.notes.find(&:tune)&.then { |note| [one.tick, note.pitch] } },
            T.nilable(T::Array[[Integer, Integer]])
          )
        end

        private

        T::Sig::WithoutRuntime.sig { params(inside: Oddities::Moments).returns(Bar) }
        def bar(inside)
          measure = T.must(inside.first).measure
          tune, others = inside
            .flat_map { |one| one.notes.map { |note| [note, one.tick] } }
            .partition { |note, _| note.tune }
            .map { |notes| notes.map { |note, tick| [tick - measure.start, note.stop - tick, note.pitch] } }
          Bar.new(length: measure.length, notes: T.must(tune) + T.must(others), tune: T.must(tune))
        end
      end
    end
  end
end
