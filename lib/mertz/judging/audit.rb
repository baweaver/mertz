# typed: strict
# frozen_string_literal: true

require "rexml/document"

module Mertz
  module Judging
    # Finds the measures of a finished tab that are awkward or impossible to play.
    # It reads any MusicXML with strings and frets.
    class Audit
      extend T::Sig

      # A note in the tab, with ties already joined. measure counts from 1.
      class Note < T::Struct
        const :measure, Integer
        const :start, Integer
        prop :stop, Integer

        # Counted from 0, the low E.
        const :string, Integer
        const :fret, Integer

        # Whether the left hand sounds it without a pluck.
        const :slurred, T::Boolean, default: false
      end

      # The movement in one measure.
      class Row < T::Struct
        extend T::Sig

        const :measure, Integer

        # Times the hand leaves its four-fret position.
        prop :moves, Integer, default: 0

        # Frets moved in all.
        prop :travel, Integer, default: 0

        # Moves to a string three or more away.
        prop :leaps, Integer, default: 0
        prop :fretted, Integer, default: 0

        T::Sig::WithoutRuntime.sig { params(frets: Integer).void }
        def move(frets)
          self.moves += 1 if frets.positive?
          self.travel += frets
        end

        T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
        def flagged
          score = MOVE_WORTH * moves + travel + leaps + FRETTED_NOTE_WORTH * fretted
          moves >= MANY_MOVES || travel >= MUCH_TRAVEL || score >= BUSY
        end
      end

      class HardGrip < T::Struct
        const :measure, Integer
        const :beat, Float
        const :frets, String
      end

      # Counts a measure as a lot of movement.

      # Strings.
      LEAP = 3
      MOVE_WORTH = 3
      FRETTED_NOTE_WORTH = 0.3
      MANY_MOVES = 2
      MUCH_TRAVEL = 5
      BUSY = 14

      # What Hand#grip calls a barre.
      HARD = 6

      # In millimeters. Grips wider than a hand are found elsewhere.
      ANY_SPAN = 200

      # The tab doesn't say how the strings are tuned, and the left hand doesn't ask.
      NO_PITCH = 0

      T::Sig::WithoutRuntime.sig { params(path: String).void }
      def initialize(path)
        @measure_starts = T.let([], T::Array[Integer])
        @notes = T.let([], T::Array[Note])
        @tempos = T.let([], T::Array[Songs::Tempos::Change])
        read(REXML::Document.new(File.read(path, encoding: "UTF-8")).root)
      end

      # Notes in the order they are played, grouped by when they start.
      T::Sig::WithoutRuntime.sig { returns(T::Array[T::Array[Note]]) }
      def chords = @notes.group_by(&:start).sort.map(&:last)

      # When each measure starts.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
      attr_reader :measure_starts

      # The movement in every measure.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Row]) }
      def rows
        hand = T.let(nil, T.nilable(Integer))
        string = T.let(nil, T.nilable(Float))
        (1..measure_starts.size).map do |measure|
          row = Row.new(measure:)
          chords_in(measure).each do |chord|
            frets = chord.map(&:fret).select(&:positive?)
            landed = landing(hand, frets:)
            middle = chord.sum(&:string).fdiv(chord.size)
            row.fretted += frets.size
            row.move((landed - hand).abs) if hand && landed
            row.leaps += 1 if string && (middle - string).abs >= LEAP
            hand, string = landed, middle
          end

          row
        end
      end

      # Moments no hand can play, counting notes still held: measure => reasons.
      T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, T::Array[String]]) }
      def impossible
        found = T.let({}, T::Hash[Integer, T::Array[String]])
        # The last fretted chord with no open string since.
        previous = T.let(nil, T.nilable(T::Array[Note]))
        chords.each do |chord|
          first = T.must(chord.first)
          reasons = overreaches(first.start)
          fretted = chord.select { |note| note.fret.positive? }
          reasons << jump(previous, to: fretted) if previous && fretted.any?
          (found[first.measure] ||= []).concat(reasons.compact) if reasons.any?
          # An open string covers the shift.
          previous = fretted.any? ? fretted : nil
        end

        found
      end

      # Chords that need four fingers, a barre or a wide spread.
      T::Sig::WithoutRuntime.sig { returns(T::Array[HardGrip]) }
      def hard_grips
        chords.select { |chord| hard?(chord) }.map do |chord|
          first = T.must(chord.first)
          frets = Array.new(Guitar::STRINGS, "x")
          chord.each { |note| frets[note.string] = note.fret.to_s }
          HardGrip.new(measure: first.measure, beat: beat_of(first), frets: frets.join(" "))
        end
      end

      # Moves that come too soon after the last one, as the tab's own JSON counts them: measure => beats.
      T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, T::Array[Float]]) }
      def hurried
        slurs = @notes.select(&:slurred).to_set { |note| [note.start, NO_PITCH] }
        late = Guitar::Haste.in(chords.map { |chord| step(chord) }, clock: T.must(@clock), slurs:).to_set
        firsts = chords.map { |chord| T.must(chord.first) }.select { |note| late.include?(note.start) }
        firsts.group_by(&:measure).transform_values { |notes| notes.map { |note| beat_of(note) } }
      end

      private

      T::Sig::WithoutRuntime.sig { params(note: Note).returns(Float) }
      def beat_of(note) = (note.start - T.must(measure_starts[note.measure - 1])).fdiv(BEAT) + 1

      # A chord as the rest of Mertz knows it, even if no hand can hold it.
      T::Sig::WithoutRuntime.sig { params(chord: T::Array[Note]).returns(Guitar::Step) }
      def step(chord)
        places = places_of(chord)
        shape = Guitar::Hand.fitted.finger(places, max_span: ANY_SPAN) || Guitar::Hand::Shape.new(places:, cost: 0.0)
        Guitar::Step.new(tick: T.must(chord.first).start, ends: {}, shape:, cost: 0.0)
      end

      T::Sig::WithoutRuntime.sig { params(chord: T::Array[Note]).returns(T::Array[Guitar::Place]) }
      def places_of(chord) = chord.map { |note| [NO_PITCH, note.string, note.fret] }

      T::Sig::WithoutRuntime.sig { params(measure: Integer).returns(T::Array[T::Array[Note]]) }
      def chords_in(measure)
        @by_measure ||= T.let(
          chords.group_by { |chord| T.must(chord.first).measure },
          T.nilable(T::Hash[Integer, T::Array[T::Array[Note]]])
        )
        @by_measure.fetch(measure, [])
      end

      # Whether a chord is awkward to hold, or can't be held at all.
      T::Sig::WithoutRuntime.sig { params(chord: T::Array[Note]).returns(T::Boolean) }
      def hard?(chord)
        shape = Guitar::Hand.fitted.finger(places_of(chord), max_span: ANY_SPAN) or return true

        Guitar::Hand.fitted.grip(shape.places, fingers: shape.fingers, barre: shape.barre) >= HARD
      end

      # Where the hand has to be for a chord. The little finger can reach one fret
      # past its position, and open strings need no hand.
      T::Sig::WithoutRuntime.sig {
        params(hand: T.nilable(Integer), frets: T::Array[Integer]).returns(T.nilable(Integer))
      }
      def landing(hand, frets:)
        low, high = frets.minmax
        return hand unless low && high
        return low if hand.nil? || low < hand
        return hand if high <= hand + Guitar::Hand::POSITION

        [1, [low, high - Guitar::Hand::POSITION + 1].min].max
      end

      # What is wrong with the notes sounding at a moment.
      T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(T::Array[T.nilable(String)]) }
      def overreaches(tick)
        sounding = @notes.select { |note| note.start <= tick && tick < note.stop }
        low, high = sounding.map(&:fret).select(&:positive?).minmax
        reasons = T.let([], T::Array[T.nilable(String)])
        if low &&
            high &&
            T.must(Guitar::Hand::FRET_MM[high]) -
            T.must(Guitar::Hand::FRET_MM[low]) > Guitar::Hand::MAX_SPAN
          reasons << "frets #{low}-#{high} at once"
        end

        reasons << "two notes on one string" if sounding.map(&:string).uniq.size < sounding.size
        reasons
      end

      # A jump that is too far for the time there is, if this is one.
      T::Sig::WithoutRuntime.sig { params(from: T::Array[Note], to: T::Array[Note]).returns(T.nilable(String)) }
      def jump(from, to:)
        start, stop = [from, to].map { |chord| T.must(chord.first).start }
        ticks = T.must(stop) - T.must(start)
        frets = Guitar::Haste.gap(from: from.map(&:fret), to: to.map(&:fret))
        return unless Guitar::Haste.too_far?(frets, ticks:, seconds: seconds(T.must(start), T.must(stop)))

        "#{frets}-fret jump in #{ticks <= Guitar::Haste::SIXTEENTH ? "a 16th" : "an 8th"}"
      end

      T::Sig::WithoutRuntime.sig { params(start: Integer, stop: Integer).returns(Float) }
      def seconds(start, stop)
        clock = T.must(@clock)
        clock.seconds_at(stop) - clock.seconds_at(start)
      end

      # --- reading -----------------------------------------------------------------

      T::Sig::WithoutRuntime.sig { params(root: REXML::Element).void }
      def read(root)
        # Notes a tie may continue.
        held = T.let({}, T::Hash[T::Array[T.untyped], Note])
        start = 0
        root.elements.each("part/measure") do |measure|
          measure_starts << start
          start += read_measure(measure, start:, held:)
        end

        @notes.sort_by!(&:start)
        @tempos << [0, Songs::Midi::DEFAULT_TEMPO] if @tempos.empty?
        @clock = T.let(Songs::Clock.new(@tempos), T.nilable(Songs::Clock))
      end

      # Returns how long the measure is.
      T::Sig::WithoutRuntime.sig do
        params(
          measure: REXML::Element,
          start: Integer,
          held: T::Hash[T::Array[T.untyped], Note]
        )
          .returns(Integer)
      end
      def read_measure(measure, start:, held:)
        # Where each voice has got to.
        cursors = T.let(Hash.new(0), T::Hash[String, Integer])
        onset = 0
        # In the order they are written, which elements.each("note|direction") doesn't keep.
        measure.each_element do |element|
          tick = start + (cursors.values.max || 0)
          next read_tempo(element, tick:) if element.name == "direction"
          next if element.name != "note"

          voice = element.elements["voice"].text
          length = element.elements["duration"].text.to_i
          unless element.elements["chord"]
            onset = T.must(cursors[voice])
            cursors[voice] = onset + length
          end

          read_note(element, voice:, start: start + onset, length:, held:)
        end

        cursors.values.max || 0
      end

      T::Sig::WithoutRuntime.sig { params(note: REXML::Element).returns(T::Boolean) }
      def slurred?(note)
        Scores::Reader::SLURS.any? { |name| note.elements["notations/technical/#{name}[@type='stop']"] }
      end

      T::Sig::WithoutRuntime.sig { params(direction: REXML::Element, tick: Integer).void }
      def read_tempo(direction, tick:)
        tempo = direction.elements["sound"]&.attributes&.[]("tempo") or return

        @tempos << [tick, tempo.to_f]
      end

      T::Sig::WithoutRuntime.sig do
        params(
          element: REXML::Element,
          voice: String,
          start: Integer,
          length: Integer,
          held: T::Hash[T::Array[T.untyped], Note]
        )
          .void
      end
      def read_note(element, voice:, start:, length:, held:)
        fret = element.elements["notations/technical/fret"]&.text&.to_i or return

        string = Guitar::STRINGS - element.elements["notations/technical/string"].text.to_i
        name = [voice, string, fret]
        # A string can go on for longer than its note is written, or not as long.
        stop = start + length + element.attributes["release"].to_i
        tied = element.get_elements("tie").any? { |tie| tie.attributes["type"] == "stop" }
        before = held[name] if tied
        if before
          before.stop = stop
        else
          note = Note.new(measure: measure_starts.size, start:, stop:, string:, fret:, slurred: slurred?(element))
          held[name] = note
          @notes << note
        end
      end
    end
  end
end
