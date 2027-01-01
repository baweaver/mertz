# typed: strict
# frozen_string_literal: true

module Mertz
  module Scanning
    # Writes what was read as MusicXML, which everything else in Mertz takes from there.
    class Engraving
      extend T::Sig

      # Into how many parts a quarter note is divided, so that tuplets come out even.
      DIVISIONS = 10_080

      # Voices are numbered through all staves of a player.
      VOICES = 4

      # The names of dynamics in the vocabulary that MusicXML has too.
      DYNAMICS = T.let(%w[p pp ppp mp mf f ff fff fp fz sf sfz sffz sfp sfpp rf rfz].freeze, T::Array[String])
      HAIRPINS = T.let({"hairpin_cres" => "crescendo", "hairpin_dim" => "diminuendo"}.freeze, T::Hash[String, String])

      # What MusicXML calls the notes that have other names there.
      TYPES = T.let({"256" => "256th", "512" => "512th"}.freeze, T::Hash[String, String])

      # Spaces after a note that something printed over it may be.
      OVER = 0.5

      # players are the places of the staves in a system that each player reads.
      T::Sig::WithoutRuntime.sig { params(measures: T::Array[Measure], players: T::Array[T::Array[Integer]]).void }
      def initialize(measures, players:)
        @measures = measures
        @players = players
      end

      T::Sig::WithoutRuntime.sig { returns(String) }
      def to_s
        document = Scores::MusicXml.document
        root = document.add_element("score-partwise", {"version" => "4.0"})
        list = add(root, "part-list")
        @players.each_index { |index|
          add(tag(list, "score-part", id: "P#{index + 1}"), "part-name", "Part #{index + 1}")
        }
        @players.each_with_index { |staves, index| write_part(tag(root, "part", id: "P#{index + 1}"), staves:) }
        document.to_s
      end

      private

      T::Sig::WithoutRuntime.sig {
        params(parent: REXML::Element, name: String, value: Scores::MusicXml::Text).returns(REXML::Element)
      }
      def add(parent, name, value = nil) = Scores::MusicXml.add(parent, name:, value:, attributes: {})

      # An element that says something in its attributes.
      T::Sig::WithoutRuntime.sig {
        params(parent: REXML::Element, name: String, attributes: String).returns(REXML::Element)
      }
      def tag(parent, name, **attributes)
        Scores::MusicXml.add(parent, name:, attributes: attributes.transform_keys(&:to_s))
      end

      T::Sig::WithoutRuntime.sig { params(part: REXML::Element, staves: T::Array[Integer]).void }
      def write_part(part, staves:)
        before = T.let({}, T::Hash[Symbol, T.untyped])
        @measures.each_with_index do |measure, index|
          element = tag(part, "measure", number: (index + 1).to_s)
          now = settings(measure, staves:, before:)
          write_attributes(element, now:, before:)
          before = now
          write_left(element, measure:)
          write_staves(element, measure:, staves:)
          write_right(element, measure:)
        end
      end

      # The key, the meter and the clefs of a measure. A staff that isn't there keeps what it had.
      T::Sig::WithoutRuntime.sig do
        params(measure: Measure, staves: T::Array[Integer], before: T::Hash[Symbol, T.untyped])
          .returns(T::Hash[Symbol, T.untyped])
      end
      def settings(measure, staves:, before:)
        cells = staves.map { |staff| measure.cells[staff] }
        cell = cells.compact.first || measure.top
        old = before.fetch(:clefs, [])
        clefs = cells.each_with_index.map { |one, index| one&.contents&.setting&.clef || old[index] || "G2" }
        {key: cell.contents.setting.key, meter: cell.meter, clefs:}
      end

      T::Sig::WithoutRuntime.sig {
        params(measure: REXML::Element, now: T::Hash[Symbol, T.untyped], before: T::Hash[Symbol, T.untyped]).void
      }
      def write_attributes(measure, now:, before:)
        return if now == before

        attributes = add(measure, "attributes")
        add(attributes, "divisions", DIVISIONS) if before.empty?
        add(add(attributes, "key"), "fifths", now[:key]) if now[:key] != before[:key]
        write_meter(attributes, meter: now[:meter]) if now[:meter] != before[:meter]
        add(attributes, "staves", now[:clefs].size) if before.empty?
        write_clefs(attributes, clefs: now[:clefs]) if now[:clefs] != before[:clefs]
      end

      T::Sig::WithoutRuntime.sig { params(attributes: REXML::Element, meter: T::Array[Integer]).void }
      def write_meter(attributes, meter:)
        time = add(attributes, "time")
        add(time, "beats", meter.first)
        add(time, "beat-type", meter.last)
      end

      T::Sig::WithoutRuntime.sig { params(attributes: REXML::Element, clefs: T::Array[String]).void }
      def write_clefs(attributes, clefs:)
        clefs.each_with_index do |name, index|
          sign, line, octaves, side = T.must(name.match(/\A(\w)(\d)(?:_(8|15)([ab]))?\z/)).captures
          clef = tag(attributes, "clef", number: (index + 1).to_s)
          add(clef, "sign", sign)
          add(clef, "line", line)
          add(clef, "clef-octave-change", "#{"-" if side == "b"}#{octaves == "15" ? 2 : 1}") if octaves
        end
      end

      T::Sig::WithoutRuntime.sig { params(element: REXML::Element, measure: Measure).void }
      def write_left(element, measure:)
        endings = measure.top.endings
        return unless measure.repeat_starts? || endings.any?

        line = tag(element, "barline", location: "left")
        tag(line, "ending", number: endings.join(","), type: "start") if endings.any?
        tag(line, "repeat", direction: "forward") if measure.repeat_starts?
      end

      T::Sig::WithoutRuntime.sig { params(element: REXML::Element, measure: Measure).void }
      def write_right(element, measure:)
        stops = measure.top.ending_stops
        return unless measure.repeat_ends? || stops

        line = tag(element, "barline", location: "right")
        tag(line, "ending", number: "1", type: "stop") if stops
        tag(line, "repeat", direction: "backward") if measure.repeat_ends?
      end

      T::Sig::WithoutRuntime.sig { params(element: REXML::Element, measure: Measure, staves: T::Array[Integer]).void }
      def write_staves(element, measure:, staves:)
        staves.each_with_index do |place, index|
          cell = measure.cells[place] or next
          cell.voices.lines.values.each_with_index do |line, number|
            above = number.zero? ? printed(cell) : []
            write_line(element, line:, above:, staff: index, measure:)
          end
        end

        move(element, by: measure.length)
      end

      # Dynamics and hairpins, with where they are.
      T::Sig::WithoutRuntime.sig { params(cell: Cell).returns(T::Array[[Float, String, String]]) }
      def printed(cell)
        dynamics = cell.contents.of("dynam").map { |mark, reading| [mark.x, "dynamics", reading.kind] }
        known = dynamics.select { |_, _, name| DYNAMICS.include?(name) }
        hairpins = cell.contents.of("hairpin").flat_map { |mark, reading|
          way = HAIRPINS[reading.name] or next []
          [[mark.box.left, "wedge", way], [mark.box.right, "wedge", "stop"]]
        }
        (known + hairpins).sort_by(&:first)
      end

      # One voice, from the start of the measure and back to it.
      T::Sig::WithoutRuntime.sig do
        params(
          element: REXML::Element,
          line: T::Array[Event],
          above: T::Array[[Float, String, String]],
          staff: Integer,
          measure: Measure
        )
          .void
      end
      def write_line(element, line:, above:, staff:, measure:)
        now = 0r
        line.sort_by(&:start).each do |event|
          length = [event.length, measure.length - event.start].min
          next unless length.positive?

          move(element, by: event.start - now)
          reach = event.x + OVER * event.mark.box.width
          write_direction(element, sign: T.must(above.shift)) while above.any? && T.must(above.first).first <= reach
          event.chord.each_with_index { |note, index|
            write_note(element, note:, length:, staff:, chord: index.positive?)
          }
          now = event.start + length
        end

        above.each { |sign| write_direction(element, sign:) }
        move(element, by: -now)
      end

      # Forward, or back if it is negative.
      T::Sig::WithoutRuntime.sig { params(element: REXML::Element, by: Rational).void }
      def move(element, by:)
        return if by.zero?

        add(add(element, by.positive? ? "forward" : "backup"), "duration", (by.abs * DIVISIONS).round)
      end

      T::Sig::WithoutRuntime.sig { params(element: REXML::Element, sign: [Float, String, String]).void }
      def write_direction(element, sign:)
        _, kind, name = sign
        type = add(add(element, "direction"), "direction-type")
        kind == "wedge" ? tag(type, "wedge", type: name) : add(add(type, "dynamics"), name)
      end

      T::Sig::WithoutRuntime.sig {
        params(element: REXML::Element, note: Event, length: Rational, staff: Integer, chord: T::Boolean).void
      }
      def write_note(element, note:, length:, staff:, chord:)
        written = add(element, "note")
        add(written, "chord") if chord
        note.note? ? write_pitch(written, note:) : add(written, "rest")
        add(written, "duration", (length * DIVISIONS).round)
        tag(written, "tie", type: "stop") if note.continues
        tag(written, "tie", type: "start") if note.tied
        add(written, "voice", note.reading.voice + VOICES * staff)
        write_type(written, note:)
        add(written, "staff", staff + 1)
      end

      T::Sig::WithoutRuntime.sig { params(element: REXML::Element, note: Event).void }
      def write_pitch(element, note:)
        pitch = add(element, "pitch")
        add(pitch, "step", note.step)
        add(pitch, "alter", note.alteration) unless note.alteration.zero?
        add(pitch, "octave", note.octave)
      end

      T::Sig::WithoutRuntime.sig { params(element: REXML::Element, note: Event).void }
      def write_type(element, note:)
        add(element, "type", TYPES.fetch(note.reading.kind, note.reading.kind))
        note.reading.dots.times { add(element, "dot") }
        tuplet = note.tuplet or return

        change = add(element, "time-modification")
        add(change, "actual-notes", tuplet.first)
        add(change, "normal-notes", tuplet.last)
      end
    end
  end
end
