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

        sig { returns(Struck) }
        attr_reader :right

        sig { returns(Struck) }
        attr_reader :left

        sig { returns(T::Array[Songs::Measure]) }
        attr_reader :measures

        # right and left are the tracks of each hand, counted from 0. pickup is in quarter
        # notes.
        sig do
          params(
            song: Songs::Midi::Song,
            right: T::Array[Integer],
            left: T::Array[Integer],
            pickup: Float
          )
            .void
        end
        def initialize(song, right:, left:, pickup:)
          @song = song
          @right = T.let(struck_in(right), Struck)
          @left = T.let(struck_in(left), Struck)
          finish = T.must(Songs::Midi.quantise(song.notes).first.map { |_, stop, _| stop }.max)
          pickup = (pickup * BEAT).round
          @measures = T.let(Songs::Measure.count(song.meters, finish:, pickup:), T::Array[Songs::Measure])
        end

        # Every moment when something is struck.
        sig { returns(T::Array[Integer]) }
        def ticks = (@right.keys | @left.keys).sort

        # When the last measure ends.
        sig { returns(Integer) }
        def finish = T.must(@measures.last).stop

        # A place such as 53.1.5, in ticks.
        sig { params(place: String).returns(Integer) }
        def tick_at(place)
          number, beat = place.split(".", 2)
          measure = @measures.find { |candidate| candidate.number == number.to_i } or
            raise(Error, "there is no measure #{number}")

          measure.start + ((beat || 1).to_f * BEAT - BEAT).round
        end

        # The other way around.
        sig { params(tick: Integer).returns(String) }
        def place_of(tick)
          measure = measure_at(tick)
          beat = (tick - measure.start).fdiv(BEAT).round(2) + 1
          "#{measure.number}.#{beat.to_s.delete_suffix(".0")}"
        end

        # How far into its beat a moment is.
        sig { params(tick: Integer).returns(Integer) }
        def into_beat(tick) = (tick - measure_at(tick).start) % BEAT

        private

        sig { params(tick: Integer).returns(Songs::Measure) }
        def measure_at(tick) = T.must(@measures.find { |measure| measure.include?(tick) })

        sig { params(tracks: T::Array[Integer]).returns(Struck) }
        def struck_in(tracks)
          notes = tracks.flat_map do |number|
            track = @song.tracks[number] or raise(Error, "there is no track #{number}")
            track.empty? ? [] : Songs::Midi.quantise(track).first
          end

          notes.group_by(&:first).transform_values { |struck| struck.map(&:last).uniq.sort }
        end
      end
    end
  end
end
