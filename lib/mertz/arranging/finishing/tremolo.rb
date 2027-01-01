# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Finishing
      # Keeps the long notes of the tune sounding by plucking them over and over, p-a-m-i. The
      # thumb starts each group of four. It plays the accompaniment that is struck there, and
      # walks through the chord in between, as in Recuerdos de la Alhambra.
      class Tremolo
        extend T::Sig

        # The thumb, and then three fingers on the tune.
        STROKES = 4

        # Which fingers. The first is the usual one, and the next two spare the ring finger.
        PATTERNS = T.let(%w[pami pimi pmim pima].freeze, T::Array[String])

        # Thirty-second and sixteenth notes, in ticks.
        LENGTHS = T.let([BEAT / 8, BEAT / 4].freeze, T::Array[Integer])

        # Strokes a second. Slower ones sound like separate notes, and few hands play faster.
        SPEEDS = T.let(6.0..14.0, T::Range[Float])

        # A note of the tune, from when it is struck until it ends or the next one starts.
        class Held < T::Struct
          const :start, Integer
          const :stop, Integer
          const :place, Guitar::Place

          # How long a stroke is.
          const :stroke, Integer
        end

        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, pattern: String).void }
        def initialize(tab, pattern: PATTERNS.fetch(0))
          raise Error, "tremolo goes #{PATTERNS.join(", ")}" unless PATTERNS.include?(pattern)

          @tab = tab
          @pattern = pattern
          @steps = T.let(tab.steps, T::Array[Guitar::Step])
        end

        # The same tab if no note of the tune is long enough.
        T::Sig::WithoutRuntime.sig { returns(Tabs::Tab) }
        def call
          rolled = held.to_h { |note| [note, strokes(note)] }.reject { |_, steps| steps.empty? }
          return @tab if rolled.empty?

          others = @steps.reject { |step| rolled.any? { |note, _| step.tick.between?(note.start, note.stop - 1) } }
          steps = [*others, *rolled.values.flatten].sort_by(&:tick)
          @tab.replaced(cut(steps), lead: lead(rolled), grids: grids(rolled.keys), tremolo: @pattern)
        end

        private

        # Each note ends where its string is plucked again, which may be by a stroke that wasn't there before.
        T::Sig::WithoutRuntime.sig { params(steps: T::Array[Guitar::Step]).returns(T::Array[Guitar::Step]) }
        def cut(steps)
          following = T.let({}, T::Hash[Integer, Integer])
          later_first = steps.reverse.map do |step|
            ends = step.shape.places.to_h { |pitch, string, _|
              [pitch, [step.ends.fetch(pitch), following.fetch(string, step.ends.fetch(pitch))].min]
            }
            step.shape.strings.each { |string| following[string] = step.tick }
            Guitar::Step.new(tick: step.tick, ends:, shape: step.shape, cost: step.cost)
          end

          later_first.reverse
        end

        # The notes of the tune that have room for a group of strokes.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Held]) }
        def held
          ticks = @tab.markings.lead.keys.sort
          sung = @steps.select { |step| @tab.markings.lead.key?(step.tick) }
          sung.filter_map do |step|
            pitch = @tab.markings.lead.fetch(step.tick)
            place = step.shape.places.find { |sounding, _, _| sounding == pitch } or next
            following = ticks.find { |tick| tick > step.tick }
            stop = T.must([step.ends.fetch(pitch), following].compact.min)
            note = Held.new(start: step.tick, stop:, place:, stroke: stroke_at(step.tick))
            note if fits?(note)
          end
        end

        # The quickest stroke that a hand can keep up.
        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(Integer) }
        def stroke_at(tick)
          LENGTHS.find { |length| speed(tick, length:) <= SPEEDS.end } || T.must(LENGTHS.last)
        end

        T::Sig::WithoutRuntime.sig { params(tick: Integer, length: Integer).returns(Float) }
        def speed(tick, length:)
          1 / (@tab.clock.seconds_at(tick + length) - @tab.clock.seconds_at(tick))
        end

        # Whether there is time for a group, and strokes can be written here. Beats in triplets
        # have to be covered from start to end, since their notes are somewhere else.
        T::Sig::WithoutRuntime.sig { params(note: Held).returns(T::Boolean) }
        def fits?(note)
          return false unless SPEEDS.cover?(speed(note.start, length: note.stroke))
          return false if note.stop - note.start < STROKES * note.stroke || note.start % note.stroke != 0

          triplets = beats(note).any? { |beat| @tab.grids.triplets?(beat) }
          !triplets || [note.start, note.stop].all? { |tick| @tab.grids.on_beat?(tick) }
        end

        T::Sig::WithoutRuntime.sig { params(note: Held).returns(T::Range[Integer]) }
        def beats(note) = @tab.grids.beat_at(note.start)..@tab.grids.beat_at(note.stop - 1)

        # The steps that take the place of a long note and what goes with it. Empty if the thumb
        # has nothing to play.
        T::Sig::WithoutRuntime.sig { params(note: Held).returns(T::Array[Guitar::Step]) }
        def strokes(note)
          group = STROKES * note.stroke
          starts = (note.start..note.stop - group).step(group).to_a
          thumbs = starts.each_with_index.map { |tick, index| thumb(note, tick:, index:) }
          return [] unless thumbs.all?

          steps = starts.zip(thumbs.compact).flat_map do |tick, thumbed|
            fingers = (1...STROKES).map { |count|
              # The last of them rings on through the stroke of the thumb.
              long = count == STROKES - 1 ? 2 : 1
              step(note.place, tick: tick + count * note.stroke, stop: tick + (count + long) * note.stroke)
            }
            [step(T.must(thumbed), tick:, stop: tick + group), *fingers]
          end

          # The last one rings on.
          last = T.must(steps.last)
          [*steps[0...-1], step(note.place, tick: last.tick, stop: note.stop)]
        end

        # What the thumb plays: the lowest note that is struck here, or the next one of the chord.
        T::Sig::WithoutRuntime.sig {
          params(note: Held, tick: Integer, index: Integer).returns(T.nilable(Guitar::Place))
        }
        def thumb(note, tick:, index:)
          chord = chord(note, tick:)
          struck = @steps.find { |step| step.tick == tick }&.shape&.places || []
          (struck & chord).min || chord[index % [chord.size, 1].max]
        end

        # What accompanies the note by now and can be held with it, from low to high.
        T::Sig::WithoutRuntime.sig { params(note: Held, tick: Integer).returns(T::Array[Guitar::Place]) }
        def chord(note, tick:)
          sounding = @steps.select { |step| step.tick <= tick && step.tick > note.start - BAR }.flat_map { |step|
            step.shape.places.select { |pitch, _, _| step.tick >= note.start || step.ends.fetch(pitch) > note.start }
          }
          latest = sounding.to_h { |place| [place[1], place] }.values.select { |place| place[1] < note.place[1] }
          latest
            .reverse
            .each_with_object([]) { |place, kept|
              kept << place if Guitar::Hand.yardstick.finger([note.place, place, *kept].sort)
            }
            .sort
        end

        T::Sig::WithoutRuntime.sig { params(place: Guitar::Place, tick: Integer, stop: Integer).returns(Guitar::Step) }
        def step(place, tick:, stop:)
          shape = T.must(Guitar::Hand.yardstick.finger([place]))
          Guitar::Step.new(tick:, ends: {place.first => stop}, shape:, cost: shape.cost)
        end

        # The tune with every stroke that a finger plays.
        T::Sig::WithoutRuntime.sig {
          params(rolled: T::Hash[Held, T::Array[Guitar::Step]]).returns(T::Hash[Integer, Integer])
        }
        def lead(rolled)
          rolled.reduce(@tab.markings.lead) do |tune, (note, steps)|
            own = steps.reject { |step| ((step.tick - note.start) % (STROKES * note.stroke)).zero? }
            tune.except(note.start).merge(own.to_h { |step| [step.tick, note.place.first] })
          end
        end

        T::Sig::WithoutRuntime.sig { params(notes: T::Array[Held]).returns(Songs::Grids) }
        def grids(notes)
          @tab
            .grids
            .merge(notes.flat_map { |note| beats(note).to_a }.to_h { |beat| [beat, Songs::Midi::BINARY_GRID] })
        end
      end
    end
  end
end
