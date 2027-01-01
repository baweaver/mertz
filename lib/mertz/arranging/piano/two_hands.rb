# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Piano
      # A piano score as what each hand strikes at every moment.
      class TwoHands
        extend T::Sig

        # Tick => pitches, from the lowest.
        Struck = T.type_alias { T::Hash[Integer, T::Array[Integer]] }

        T::Sig::WithoutRuntime.sig { returns(Struck) }
        attr_reader :right

        T::Sig::WithoutRuntime.sig { returns(Struck) }
        attr_reader :left

        T::Sig::WithoutRuntime.sig { returns(T::Array[Songs::Measure]) }
        attr_reader :measures

        # right and left are the tracks of each hand, counted from 0.
        T::Sig::WithoutRuntime.sig do
          params(
            song: Songs::Midi::Song,
            right: T::Array[Integer],
            left: T::Array[Integer]
          )
            .void
        end
        def initialize(song, right:, left:)
          @tracks = T.let(song.snapped, T::Array[T::Array[Span]])
          @right = T.let(struck_in(right), Struck)
          @left = T.let(struck_in(left), Struck)
          finish = T.must(@tracks.flatten(1).map { |_, stop, _| stop }.max)
          @measures = T.let(song.measures(finish:), T::Array[Songs::Measure])
        end

        # Every moment when something is struck.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
        def ticks = (@right.keys | @left.keys).sort

        # When the last measure ends.
        T::Sig::WithoutRuntime.sig { returns(Integer) }
        def finish = T.must(@measures.last).stop

        # A place such as 53.1.5, in ticks.
        T::Sig::WithoutRuntime.sig { params(place: String).returns(Integer) }
        def tick_at(place)
          number, beat = place.split(".", 2)
          measure = @measures.find { |candidate| candidate.number == number.to_i } or
            raise(Error, "there is no measure #{number}")

          measure.start + ((beat || 1).to_f * BEAT - BEAT).round
        end

        # The other way around.
        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(String) }
        def place_of(tick)
          measure = measure_at(tick)
          beat = (tick - measure.start).fdiv(BEAT).round(2) + 1
          "#{measure.number}.#{beat.to_s.delete_suffix(".0")}"
        end

        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(T::Boolean) }
        def on_beat?(tick) = measure_at(tick).on_beat?(tick)

        # When the beat that a moment is in is over.
        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(Integer) }
        def beat_after(tick)
          measure = measure_at(tick)
          tick - measure.into_beat(tick) + measure.beat
        end

        private

        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(Songs::Measure) }
        def measure_at(tick) = T.must(@measures.find { |measure| measure.include?(tick) })

        T::Sig::WithoutRuntime.sig { params(tracks: T::Array[Integer]).returns(Struck) }
        def struck_in(tracks)
          notes = tracks.flat_map { |number| @tracks[number] or raise(Error, "there is no track #{number}") }

          notes.group_by(&:first).transform_values { |struck| struck.map(&:last).uniq.sort }
        end
      end
    end
  end
end
