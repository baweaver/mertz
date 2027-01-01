# typed: strict
# frozen_string_literal: true

module Mertz
  module Scores
    # A note to add. offset and duration count quarter notes from the start of a bar.
    class AddedNote < T::Struct
      const :pitch, Theory::Pitch
      const :bar, Bar
      const :offset, Rational
      const :duration, Rational
    end

    # Adds a voice to the first part of a score and leaves everything already there
    # alone. Added notes get noteheads in parentheses, since a player should be able
    # to see what the arranger put in.
    class Writer
      extend T::Sig

      # A length in quarter notes => its name and how many dots it has.
      LENGTHS = T.let(
        {
          4r => ["whole", 0],
          3r => ["half", 1],
          2r => ["half", 0],
          3 / 2r => ["quarter", 1],
          1r => ["quarter", 0],
          3 / 4r => ["eighth", 1],
          1 / 2r => ["eighth", 0],
          3 / 8r => ["16th", 1],
          1 / 4r => ["16th", 0],
          1 / 8r => ["32nd", 0],
          1 / 16r => ["64th", 0]
        }.freeze,
        T::Hash[Rational, [String, Integer]]
      )

      # The same for notes of which three take the time of two.
      TRIPLETS = T.let(
        {
          8 / 3r => ["whole", 0],
          4 / 3r => ["half", 0],
          2 / 3r => ["quarter", 0],
          1 / 3r => ["eighth", 0],
          1 / 6r => ["16th", 0],
          1 / 12r => ["32nd", 0]
        }.freeze,
        T::Hash[Rational, [String, Integer]]
      )

      T::Sig::WithoutRuntime.sig { params(score: Score).void }
      def initialize(score)
        @score = score
        @part = T.let(score.document.root.elements["part"], REXML::Element)
        # How many make a quarter note, as the file counts.
        @divisions = T.let(1, Integer)
        @voice = T.let((T.must(score.notes.map { |note| note.voice.to_i }.max) + 1).to_s, String)
      end

      # Writes the score with these notes, and a chord symbol for each harmony.
      T::Sig::WithoutRuntime.sig {
        params(path: String, notes: T::Array[AddedNote], symbols: T::Array[Harmonizing::Harmony]).void
      }
      def write(path, notes:, symbols: [])
        times = notes.flat_map { |note| [note.offset, note.duration] }
        refine_divisions(times + symbols.map { |harmony| harmony.onset - harmony.bar.start })
        added, marks = notes.group_by(&:bar), symbols.group_by(&:bar)
        @part.get_elements("measure").zip(@score.bars) do |measure, bar|
          divisions = measure.elements["attributes/divisions"]
          @divisions = divisions.text.to_i if divisions
          next unless added.key?(bar) || marks.key?(bar)

          write_bar(measure, bar:, notes: added.fetch(bar, []), symbols: marks.fetch(bar, []))
        end

        File.write(path, @score.document.to_s)
      end

      private

      # Durations are whole numbers of divisions, so finer notes need finer divisions.
      T::Sig::WithoutRuntime.sig { params(times: T::Array[Rational]).void }
      def refine_divisions(times)
        finest = times.map(&:denominator).reduce(1, :lcm)
        existing = @part
          .get_elements(
            "measure/attributes/divisions"
          )
          .map { |element| element.text.to_i }
        factor = existing.map { |divisions| finest / divisions.gcd(finest) }.reduce(1, :lcm)
        REXML::XPath.each(@part, ".//divisions | .//duration") { |element|
          element.text = (element.text.to_f * factor).round.to_s
        }
      end

      # Goes back to the start of the bar and adds the new voice from there.
      T::Sig::WithoutRuntime.sig do
        params(
          measure: REXML::Element,
          bar: Bar,
          notes: T::Array[AddedNote],
          symbols: T::Array[Harmonizing::Harmony]
        )
          .void
      end
      def write_bar(measure, bar:, notes:, symbols:)
        move(measure, by: -length_of(measure))
        chords = notes.group_by(&:offset)
        marks = symbols.to_h { |harmony| [harmony.onset - bar.start, harmony.chord] }
        position = 0r
        (chords.keys | marks.keys).sort.each do |offset|
          move(measure, by: offset - position)
          position = offset
          mark = marks[offset]
          write_symbol(measure, chord: mark) if mark
          chord = chords[offset] or next

          write_chord(measure, notes: chord)
          position += T.must(chord.first).duration
        end

        move(measure, by: bar.length - position)
      end

      # Moves the cursor in a measure, forward or back.
      T::Sig::WithoutRuntime.sig { params(measure: REXML::Element, by: Rational).void }
      def move(measure, by:)
        return if by.zero?

        MusicXml.add(
          measure.add_element(by.positive? ? "forward" : "backup"),
          name: "duration",
          value: (by.abs * @divisions).to_i
        )
      end

      # Where the cursor stands after the last thing already written in the bar.
      T::Sig::WithoutRuntime.sig { params(measure: REXML::Element).returns(Rational) }
      def length_of(measure)
        measure.elements.to_a.sum(0r) do |element|
          length = Rational(element.elements["duration"]&.text.to_f.round, @divisions)
          case element.name
          when "backup"
            -length
          when "forward"
            length
          when "note"
            element.elements["chord"] || element.elements["grace"] ? 0r : length
          else
            0r
          end
        end
      end

      # A length without a symbol of its own becomes several notes tied together.
      T::Sig::WithoutRuntime.sig { params(measure: REXML::Element, notes: T::Array[AddedNote]).void }
      def write_chord(measure, notes:)
        pieces = note_values(T.must(notes.first).duration)
        pieces.each_with_index do |length, index|
          ties = []
          ties << "stop" if index.positive?
          ties << "start" if index < pieces.size - 1
          notes.sort_by(&:pitch).each_with_index { |note, place|
            write_note(measure, note:, length:, ties:, with_previous: place.positive?)
          }
        end
      end

      # Splits a length into note values that notation has symbols for. Thirds of a beat are triplets throughout.
      T::Sig::WithoutRuntime.sig { params(duration: Rational).returns(T::Array[Rational]) }
      def note_values(duration)
        pieces = T.let([], T::Array[Rational])
        left = duration
        values = (duration.denominator % Tabs::NoteValue::NOTES_IN_TRIPLET).zero? ? TRIPLETS : LENGTHS
        while (piece = values.keys.find { |length| length <= left })
          pieces << piece
          left -= piece
        end

        raise Error, "there is no way to write a note of #{duration} quarter notes" if left.positive?

        pieces
      end

      # MusicXML asks for the parts of a note in this order.
      T::Sig::WithoutRuntime.sig do
        params(
          measure: REXML::Element,
          note: AddedNote,
          length: Rational,
          ties: T::Array[String],
          with_previous: T::Boolean
        )
          .void
      end
      def write_note(measure, note:, length:, ties:, with_previous:)
        type, dots = LENGTHS[length] || TRIPLETS.fetch(length)
        element = measure.add_element("note")
        element.add_element("chord") if with_previous
        write_pitch(element, pitch: note.pitch)
        MusicXml.add(element, name: "duration", value: (length * @divisions).to_i)
        ties.each { |tie| element.add_element("tie", "type" => tie) }
        MusicXml.add(element, name: "voice", value: @voice)
        MusicXml.add(element, name: "type", value: type)
        dots.times { element.add_element("dot") }
        write_triplet(element) if TRIPLETS.key?(length)
        MusicXml.add(element, name: "notehead", value: "normal").add_attribute("parentheses", "yes")
        if @part.elements["measure/attributes/staves"]
          MusicXml.add(element, name: "staff", value: "1")
        end

        write_ties(element, ties:) if ties.any?
      end

      T::Sig::WithoutRuntime.sig { params(element: REXML::Element).void }
      def write_triplet(element)
        triplet = element.add_element("time-modification")
        MusicXml.add(triplet, name: "actual-notes", value: Tabs::NoteValue::NOTES_IN_TRIPLET)
        MusicXml.add(triplet, name: "normal-notes", value: Tabs::NoteValue::NOTES_REPLACED)
      end

      # A tie is written twice, for playback and for the page.
      T::Sig::WithoutRuntime.sig { params(element: REXML::Element, ties: T::Array[String]).void }
      def write_ties(element, ties:)
        notations = element.add_element("notations")
        ties.each { |tie| notations.add_element("tied", "type" => tie) }
      end

      T::Sig::WithoutRuntime.sig { params(element: REXML::Element, pitch: Theory::Pitch).void }
      def write_pitch(element, pitch:)
        written = Theory::Pitch.new(midi: pitch.midi + @score.written_shift, fifths: pitch.fifths)
        node = element.add_element("pitch")
        write_name(node, fifths: written.fifths)
        MusicXml.add(node, name: "octave", value: written.octave)
      end

      T::Sig::WithoutRuntime.sig { params(measure: REXML::Element, chord: Theory::Chord).void }
      def write_symbol(measure, chord:)
        harmony = measure.add_element("harmony", "placement" => "above")
        write_name(harmony.add_element("root"), fifths: chord.root, prefix: "root-")
        MusicXml.add(harmony, name: "kind", value: chord.quality.kind).add_attribute(
          "text",
          chord.quality.symbol
        )
        if chord.inverted?
          write_name(harmony.add_element("bass"), fifths: chord.bass, prefix: "bass-")
        end
      end

      # A note name as a letter and an alteration in semitones.
      T::Sig::WithoutRuntime.sig { params(element: REXML::Element, fifths: Integer, prefix: String).void }
      def write_name(element, fifths:, prefix: "")
        name = Theory::Fifths.spell(fifths)
        alter = Theory::Fifths.accidentals(name.delete_prefix(T.must(name[0])))
        MusicXml.add(element, name: "#{prefix}step", value: name[0])
        MusicXml.add(element, name: "#{prefix}alter", value: alter) unless alter.zero?
      end
    end
  end
end
