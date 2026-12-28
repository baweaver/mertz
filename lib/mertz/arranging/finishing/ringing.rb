# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Finishing
      # Lets the accompaniment ring on after the time that is written, as the pedal of a piano does. A string goes on for
      # nothing as long as nobody needs it. A note ends where its string is struck again, where one hand can't hold it
      # together with what comes, where a note a half step away is struck, where the measure ends, or where the music
      # falls silent. The tune is as long as it was written.
      class Ringing
        extend T::Sig

        # The frets that a hand covers without moving, counted from its first finger.
        REACH = 3

        # In ticks: a silence at least this long is meant, and nothing rings into it.
        REST = T.let(BEAT / 2, Integer)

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

        sig { params(tab: Tabs::Tab).returns(Tabs::Tab) }
        def self.of(tab) = new(tab).call

        sig { params(tab: Tabs::Tab).void }
        def initialize(tab)
          @tab = tab
          @held = T.let([], T::Array[Held])
          # The last tick at which anything is written to sound, up to here.
          @sounding = T.let(0, Integer)
        end

        sig { returns(Tabs::Tab) }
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
        sig { params(step: Guitar::Step).returns(T::Array[Held]) }
        def strike(step)
          let_go(@held, at: @sounding) if step.tick - @sounding >= REST
          let_go(@held.select { |note| note.bar <= step.tick || ended_by?(step.shape, note:) }, at: step.tick)
          make_room(step)
          @sounding = T.must([@sounding, *step.ends.values].max)
          begun(step).each { |note| @held << note }
        end

        # A note rings no longer than its measure.
        sig { params(notes: T::Array[Held], at: Integer).void }
        def let_go(notes, at:)
          notes.each { |note| note.stop = [at, note.bar].min }
          @held -= notes
        end

        sig { params(shape: Guitar::Hand::Shape, note: Held).returns(T::Boolean) }
        def ended_by?(shape, note:)
          return true if shape.strings.include?(note.string)
          return true if shape.pitches.any? { |pitch| (pitch - note.pitch).abs == 1 }

          !note.fret.zero? && !one_hand?([*shape.frets, note.fret])
        end

        # Lets go of the oldest notes until one hand can hold the rest. Those that are written to last stay for longest.
        sig { params(step: Guitar::Step).void }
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
        sig { params(frets: T::Array[Integer]).returns(T::Boolean) }
        def one_hand?(frets)
          low = T.must(frets.min)
          T.must(frets.max) - low <= REACH && frets.count { |fret| fret > low } < Guitar::Hand::FINGERS
        end

        sig { params(step: Guitar::Step).returns(T::Array[Held]) }
        def begun(step)
          bar = @tab.measure_at(step.tick).stop
          tune = @tab.markings.lead[step.tick]
          step.shape.places.map do |pitch, string, fret|
            written = step.ends.fetch(pitch)
            Held.new(pitch:, string:, fret:, written:, bar: pitch == tune ? written : [bar, written].max)
          end
        end
      end
    end
  end
end
