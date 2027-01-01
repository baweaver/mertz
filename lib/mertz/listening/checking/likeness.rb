# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Checking
      # How much of a recording's music a tab carries, from 0 to 100. Every part is compared
      # with what the tab gets in the wrong place of the same recording, so luck counts for
      # nothing. It can't tell whether a tab is beautiful.
      class Likeness
        extend T::Sig

        # What each part is worth.
        PARTS = T.let(
          {rhythm: 0.3, moments: 0.3, harmony: 0.25, flow: 0.15}.freeze,
          T::Hash[Symbol, Float]
        )

        # A part that fails altogether still counts as this much.
        LEAST = 0.01

        # Seconds: how near counts as together, and a gap that is heard as a stop.
        NEAR = 0.06
        STOP = 0.5

        # Seconds to the wrong places. They fall on different parts of a beat, or a steady song
        # would sound right anywhere.
        ELSEWHERE = T.let([37.11, 41.37, 43.6, 59.23, 71.49].freeze, T::Array[Float])

        # A start stands out from the frames around it by this much, and counts up to this much.
        STANDS_OUT = 0.25
        STRONGEST = 2.0
        APART = 3

        # Frames after a start in which its harmony is heard, and how loud a note there is.
        HARMONY = 12
        HEARD = 0.3

        Moments = T.type_alias { Judging::Oddities::Moments }

        # A frame and how strongly something starts there.
        Start = T.type_alias { [Integer, Float] }

        # Every moment counts when it is in the recording. A tab rounds small changes of tempo, which
        # nobody hears, but which add up to a second in a whole song.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, reading: Sections::Reading).returns(Likeness) }
        def self.of(tab, reading:)
          moments = Judging::Oddities.moments(tab).map { |one|
            Judging::Oddities::Moment.new(
              tick: one.tick,
              seconds: reading.grid.time_at(one.tick),
              measure: one.measure,
              notes: one.notes
            )
          }
          new(moments, ear: reading.ear)
        end

        # The seconds of the moments are those of the recording.
        T::Sig::WithoutRuntime.sig { params(moments: Moments, ear: Sections::Ear).void }
        def initialize(moments, ear:)
          @moments = moments
          @ear = ear
          @starts = T.let(starts, T::Array[Start])
        end

        T::Sig::WithoutRuntime.sig { returns(Integer) }
        def score
          (100 * PARTS.map { |part, weight| [T.must(parts[part]), LEAST].max ** weight }.reduce(1.0, :*)).round
        end

        # Each part from 0 to 1.
        T::Sig::WithoutRuntime.sig { returns(T::Hash[Symbol, Float]) }
        def parts
          @parts ||= T.let(
            begin
              here = rows
              harmony = harmony_in(here)
              {
                rhythm: beyond(on_time(here), luck { |there| on_time(there) }),
                moments: beyond(caught(here), luck { |there| caught(there) }),
                harmony: beyond(harmony.max || 0.0, harmony.sum(0.0) / harmony.size),
                flow: flow(here)
              }
            end,
            T.nilable(T::Hash[Symbol, Float])
          )
        end

        T::Sig::WithoutRuntime.sig { returns(String) }
        def to_s
          "#{score} (#{parts.map { |name, value| "#{name} #{(100 * value).round}" }.join(", ")})"
        end

        private

        T::Sig::WithoutRuntime.sig { params(value: Float, luck: Float).returns(Float) }
        def beyond(value, luck) = ((value - luck) / (1 - luck)).clamp(0.0, 1.0)

        T::Sig::WithoutRuntime.sig { returns(T::Array[Start]) }
        def starts
          activity = @ear.activity
          (APART...activity.size - APART).filter_map do |row|
            here = T.must(activity[row])
            top = T.must(activity[row - APART..row + APART]).max
            [row, [here, STRONGEST].min] if here > STANDS_OUT && here == top
          end
        end

        # Where every moment falls in the recording, or in a wrong place some seconds away.
        T::Sig::WithoutRuntime.sig { params(away: Float).returns(T::Array[Integer]) }
        def rows(away: 0.0)
          @moments.map { |moment| (@ear.row_at(moment.seconds + away)) % @ear.size }
        end

        # The average over the wrong places.
        T::Sig::WithoutRuntime.sig {
          params(blk: T.proc.params(rows: T::Array[Integer]).returns(Float)).returns(Float)
        }
        def luck(&blk) = ELSEWHERE.sum(0.0) { |away| blk.call(rows(away:)) } / ELSEWHERE.size

        T::Sig::WithoutRuntime.sig { params(time: Float).returns(T::Boolean) }
        def start_near?(time)
          row, near = time / Sections::Ear::STEP, NEAR / Sections::Ear::STEP
          following = @starts.bsearch { |start, _| start >= row - near }
          !following.nil? && following.first <= row + near
        end

        # The share of the tab's moments at which something starts.
        T::Sig::WithoutRuntime.sig { params(rows: T::Array[Integer]).returns(Float) }
        def on_time(rows) = rows.count { |row| start_near?(row * Sections::Ear::STEP) }.fdiv(rows.size)

        # The share of what starts, by strength, that the tab has.
        T::Sig::WithoutRuntime.sig { params(rows: T::Array[Integer]).returns(Float) }
        def caught(rows)
          sorted, near = rows.sort, NEAR / Sections::Ear::STEP
          hit = @starts.sum(0.0) { |row, strength|
            following = sorted.bsearch { |one| one >= row - near }
            following && following <= row + near ? strength : 0.0
          }
          hit / @starts.sum(0.0, &:last)
        end

        # The share of the tab's notes that sound there, for each key it could be in.
        T::Sig::WithoutRuntime.sig { params(rows: T::Array[Integer]).returns(T::Array[Float]) }
        def harmony_in(rows)
          heard = rows.map { |row| names_at(row) }
          count = @moments.sum { |moment| moment.notes.size }
          (0...OCTAVE).map do |by|
            @moments
              .zip(heard)
              .sum { |moment, names|
                moment.notes.count { |note| T.must(names).include?((note.pitch + by) % OCTAVE) }
              }
              .fdiv(count)
          end
        end

        T::Sig::WithoutRuntime.sig { params(row: Integer).returns(T::Set[Integer]) }
        def names_at(row)
          Sections::Ear::PITCHES
            .select { |pitch| @ear.loudest(pitch, rows: row..row + HARMONY) > HEARD }
            .to_set { |pitch|
              pitch % OCTAVE
            }
        end

        # How much of the time the tab goes on where the recording does.
        T::Sig::WithoutRuntime.sig { params(rows: T::Array[Integer]).returns(Float) }
        def flow(rows)
          sorted, near = rows.sort, NEAR / Sections::Ear::STEP
          stopped = sorted.each_cons(2).sum(0.0) { |one, other|
            one, other = T.must(one), T.must(other)
            between = @starts.count { |row, _| row > one + near && row < other - near }
            (other - one) * Sections::Ear::STEP > STOP && between >= 2 ? (other - one).to_f : 0.0
          }
          1.0 - stopped / (T.must(sorted.last) - T.must(sorted.first))
        end
      end

    end
  end
end
