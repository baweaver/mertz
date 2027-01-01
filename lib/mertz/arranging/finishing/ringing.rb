# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Finishing
      # Lets the accompaniment ring on after the time that is written, as the pedal of a piano does. A string goes on for
      # nothing as long as nobody needs it. A note ends where its string is struck again, where one hand can't hold it
      # together with what comes, where a note one or two half steps away is struck, where the measure ends, or where the music
      # falls silent. The tune is as long as it was written.
      #
      # Not all music wants that. Only a measure rings whose accompaniment is a broken chord or stays on one harmony. One
      # that is played short, or whose bass walks, stays as dry as it was written.
      class Ringing
        extend T::Sig

        # The frets that a hand covers without moving, counted from its first finger.
        REACH = 3

        # In ticks: a silence at least this long is meant, and nothing rings into it.
        REST = T.let(BEAT / 2, Integer)

        # The fewest accompanying moments that make a broken chord, and the share of its moves that may be steps.
        BROKEN = 3
        STEPS = 0.35
        STEP = 2

        # A harmony has no more names than this, and a bass that changes at least so many times in a measure may walk.
        NAMES = 4
        BASSES = 2

        # D3. What lies under it is a bass.
        LOW = 50

        # Notes that fill less than this share of the time until the next one are meant to be short.
        FULL = 0.6

        # A note that somebody holds.
        class Held < T::Struct
          const :pitch, Integer
          const :string, Integer
          const :fret, Integer

          # Until when it is written, and the furthest that it may ring.
          const :written, Integer
          const :bar, Integer
          prop :stop, T.nilable(Integer)
        end

        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(Tabs::Tab) }
        def self.of(tab) = new(tab).call

        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).void }
        def initialize(tab)
          @tab = tab
          @held = T.let([], T::Array[Held])
          # The last tick at which anything is written to sound, up to here.
          @sounding = T.let(0, Integer)
        end

        T::Sig::WithoutRuntime.sig { returns(Tabs::Tab) }
        def call
          struck = @tab.steps.map { |step| [step, strike(step)] }
          let_go(@held, at: @sounding)
          steps = struck.map { |step, notes|
            ends = notes.to_h { |note| [note.pitch, [note.written, T.must(note.stop)].max] }
            Guitar::Step.new(tick: step.tick, ends:, shape: step.shape, cost: step.cost)
          }
          @tab.replaced(steps)
        end

        private

        # Ends what can't go on into a step, and begins its notes.
        T::Sig::WithoutRuntime.sig { params(step: Guitar::Step).returns(T::Array[Held]) }
        def strike(step)
          let_go(@held, at: @sounding) if step.tick - @sounding >= REST
          let_go(@held.select { |note| note.bar <= step.tick || ended_by?(step.shape, note:) }, at: step.tick)
          make_room(step)
          @sounding = T.must([@sounding, *step.ends.values].max)
          begun(step).each { |note| @held << note }
        end

        # A note rings no longer than its measure.
        T::Sig::WithoutRuntime.sig { params(notes: T::Array[Held], at: Integer).void }
        def let_go(notes, at:)
          notes.each { |note| note.stop = [at, note.bar].min }
          @held -= notes
        end

        T::Sig::WithoutRuntime.sig { params(shape: Guitar::Hand::Shape, note: Held).returns(T::Boolean) }
        def ended_by?(shape, note:)
          return true if shape.strings.include?(note.string)
          return true if shape.pitches.any? { |pitch| (pitch - note.pitch).abs.between?(1, 2) }

          !note.fret.zero? && !one_hand?([*shape.frets, note.fret])
        end

        # Lets go of the oldest notes until one hand can hold the rest. Those that are written to last stay for longest.
        T::Sig::WithoutRuntime.sig { params(step: Guitar::Step).void }
        def make_room(step)
          return if step.shape.frets.empty?

          fretted = @held.reject { |note| note.fret.zero? }.sort_by { |note|
            [note.written > step.tick ? 1 : 0, note.written]
          }
          until one_hand?([*step.shape.frets, *fretted.map(&:fret)]) || fretted.empty?
            let_go(fretted.shift(1), at: step.tick)
          end
        end

        # A first finger can lie across the strings, and each of the others holds one note.
        T::Sig::WithoutRuntime.sig { params(frets: T::Array[Integer]).returns(T::Boolean) }
        def one_hand?(frets)
          low = T.must(frets.min)
          T.must(frets.max) - low <= REACH && frets.count { |fret| fret > low } < Guitar::Hand::FINGERS
        end

        T::Sig::WithoutRuntime.sig { params(step: Guitar::Step).returns(T::Array[Held]) }
        def begun(step)
          measure = @tab.measure_at(step.tick)
          bar = ringing.include?(measure.start) ? measure.stop : 0
          tune = @tab.markings.lead[step.tick]
          step.shape.places.map do |pitch, string, fret|
            written = step.ends.fetch(pitch)
            Held.new(pitch:, string:, fret:, written:, bar: pitch == tune ? written : [bar, written].max)
          end
        end

        # Where the measures start that want to ring.
        T::Sig::WithoutRuntime.sig { returns(T::Set[Integer]) }
        def ringing
          @ringing ||= T.let(
            begin
              measures = @tab.steps.group_by { |step| @tab.measure_at(step.tick).start }
              measures.select { |_, steps| rings?(steps) }.keys.to_set
            end,
            T.nilable(T::Set[Integer])
          )
        end

        T::Sig::WithoutRuntime.sig { params(steps: T::Array[Guitar::Step]).returns(T::Boolean) }
        def rings?(steps)
          under = steps.map { |step| step.ends.reject { |pitch, _| pitch == @tab.markings.lead[step.tick] } }
          heard = under.reject(&:empty?)
          return false if heard.empty? || short?(steps) || walks?(heard)

          broken?(heard) || heard.flat_map(&:keys).uniq { |pitch| pitch % OCTAVE }.size <= NAMES
        end

        # Whether most of it is let go long before the next note.
        T::Sig::WithoutRuntime.sig { params(steps: T::Array[Guitar::Step]).returns(T::Boolean) }
        def short?(steps)
          gaps = Common::Neighbors.in(steps).map { |one, other|
            [T.must(one.ends.values.max) - one.tick, other.tick - one.tick]
          }
          return false if gaps.empty?

          gaps.sum { |length, gap| [length, gap].min } < FULL * gaps.sum(&:last)
        end

        # Whether the bass goes from step to step under it.
        T::Sig::WithoutRuntime.sig { params(heard: T::Array[T::Hash[Integer, Integer]]).returns(T::Boolean) }
        def walks?(heard)
          low = heard
            .map { |ends| T.must(ends.keys.min) }
            .select { |pitch| pitch < LOW }
            .chunk_while { |one, other| one == other }
            .map(&:first)
          moves = Common::Neighbors.in(low)
          moves.size >= BASSES &&
            moves.count { |one, other| (T.must(one) - T.must(other)).abs <= STEP } *
            2 > moves.size
        end

        # Single notes that leap from one to the next.
        T::Sig::WithoutRuntime.sig { params(heard: T::Array[T::Hash[Integer, Integer]]).returns(T::Boolean) }
        def broken?(heard)
          single = heard.select(&:one?).map { |ends| T.must(ends.keys.first) }
          return false if single.uniq.size < BROKEN

          moves = Common::Neighbors.in(single)
          moves.count { |one, other| (one - other).abs <= STEP } <= STEPS * moves.size
        end
      end
    end
  end
end
