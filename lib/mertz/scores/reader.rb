# typed: strict
# frozen_string_literal: true

require "rexml/document"
require "zip"

module Mertz
  module Scores
    # Turns a MusicXML file into the notes and bars of a Score, at sounding pitch.
    class Reader
      extend T::Sig

      MAX_BYTES = 30_000_000

      # D3. Guitar music that stays above it is probably at written pitch
      LOWEST_WRITTEN_NOTE = 50
      SEMITONES = T.let(
        {"C" => 0, "D" => 2, "E" => 4, "F" => 5, "G" => 7, "A" => 9, "B" => 11}.freeze,
        T::Hash[String, Integer]
      )

      # What the attributes of a part say at the moment.
      class Setting < T::Struct
        # How many make a quarter note.
        prop :divisions, Integer, default: 1

        # Semitones from the page to what sounds.
        prop :shift, Integer, default: 0
        prop :beats, Integer, default: 4
        prop :beat_type, Integer, default: 4
        prop :fifths, Integer, default: 0
      end

      # A note as it stands in the file, before its bar is known and ties are joined.
      class RawNote < T::Struct
        extend T::Sig

        const :pitch, Theory::Pitch
        const :index, Integer
        const :offset, Rational
        const :duration, Rational
        const :part, String
        const :staff, String
        const :voice, String
        const :ties, T::Array[String]

        # Whether the left hand sounds it from the note before, on a guitar.
        const :slurred, T::Boolean, default: false

        # The same note in another measure.
        T::Sig::WithoutRuntime.sig { params(index: Integer).returns(RawNote) }
        def in_measure(index) = RawNote.new(pitch:, index:, offset:, duration:, part:, staff:, voice:, ties:, slurred:)
      end

      # Where a dynamic is printed, and its name. Also for a tempo, and its number.
      class Mark < T::Struct
        const :index, Integer
        const :offset, Rational
        const :name, String

        # Which hairpin starts or stops there, since several can go on at once.
        const :line, String, default: ""
      end

      # What each of these does to the place in the measure, times its length.
      STEPS = T.let({"backup" => -1, "forward" => 1}.freeze, T::Hash[String, Integer])

      # What guitar music calls its slurs.
      SLURS = T.let(%w[hammer-on pull-off].freeze, T::Array[String])

      # Of a quarter note. What is off by less than the shortest note that anybody prints, a 128th, is off by accident.
      HAIR = T.let(Rational(1, 32), Rational)

      # Where a compressed score says which of its files is the score.
      CONTAINER = "META-INF/container.xml"

      class << self
        extend T::Sig

        T::Sig::WithoutRuntime.sig { params(path: String).returns(REXML::Document) }
        def parse(path)
          document = REXML::Document.new(text_of(path))
          return document if document.root&.name == "score-partwise"

          raise(
            Error,
            "#{path}: expected score-partwise MusicXML. " \
              "Re-export it from a notation program."
          )
        rescue REXML::ParseException => e
          raise Error, "#{path}: not readable as MusicXML (#{e.message.lines.first&.strip})"
        end

        # The text of a score file, unpacked if it is compressed.
        T::Sig::WithoutRuntime.sig { params(path: String).returns(String) }
        def text_of(path)
          raise Error, "#{path}: no such file" unless File.file?(path)
          raise Error, "#{path}: score is too large" if File.size(path) > MAX_BYTES

          refuse_midi(path)
          compressed?(path) ? unpacked(path) : without_entities(File.binread(path))
        rescue Zip::Error => e
          raise Error, "#{path}: damaged compressed score (#{e.message})"
        end

        private

        T::Sig::WithoutRuntime.sig { params(path: String).void }
        def refuse_midi(path)
          return unless File.binread(path, Songs::Midi::HEADER.size) == Songs::Midi::HEADER

          raise(
            Error,
            "#{path} is a MIDI file, and this needs MusicXML. Open it in a notation program and save it as that."
          )
        end

        T::Sig::WithoutRuntime.sig { params(path: String).returns(T::Boolean) }
        def compressed?(path) = File.binread(path, 2) == "PK"

        T::Sig::WithoutRuntime.sig { params(text: String).returns(String) }
        def without_entities(text)
          return text unless text.delete("\0").include?("<!ENTITY")

          raise Error, "Mertz refuses files that declare XML entities"
        end

        T::Sig::WithoutRuntime.sig { params(path: String).returns(String) }
        def unpacked(path)
          Zip::File.open(path) do |archive|
            container = REXML::Document.new(contents(archive, name: CONTAINER))
            score = container.root&.elements&.[]("//rootfile")&.attributes&.[]("full-path")
            raise Error, "The compressed score doesn't say which of its files is the score" unless score

            contents(archive, name: score)
          end
        end

        T::Sig::WithoutRuntime.sig { params(archive: Zip::File, name: String).returns(String) }
        def contents(archive, name:)
          entry = archive.find_entry(name)
          raise Error, "Compressed score is missing #{name}" unless entry
          raise Error, "Score is too large" if entry.size > MAX_BYTES

          without_entities(entry.get_input_stream.read)
        end
      end

      T::Sig::WithoutRuntime.sig { returns(REXML::Document) }
      attr_reader :document

      T::Sig::WithoutRuntime.sig { returns(T::Array[Note]) }
      attr_reader :notes

      T::Sig::WithoutRuntime.sig { returns(T::Array[Bar]) }
      attr_reader :bars

      # When each printed dynamic comes, in quarter notes, and its name.
      T::Sig::WithoutRuntime.sig { returns(T::Array[[Rational, String]]) }
      def dynamics = @marks.map { |mark| [T.must(@bars[mark.index]).start + mark.offset, mark.name] }

      # Each hairpin: when it starts and stops, in quarter notes, and crescendo or diminuendo.
      T::Sig::WithoutRuntime.sig { returns(T::Array[[Rational, Rational, String]]) }
      def hairpins
        open = T.let({}, T::Hash[String, [Rational, String]])
        hairpin_ends.filter_map do |mark|
          time = T.must(@bars[mark.index]).start + mark.offset
          if mark.name == Songs::Loudness::STOP
            start, name = open.delete(mark.line)
            [start, time, name] if start && name && start < time
          else
            open[mark.line] = [time, mark.name]
            nil
          end
        end
      end

      # What is printed over the music, such as dolce, and when, in quarter notes.
      T::Sig::WithoutRuntime.sig { returns(T::Array[[Rational, String]]) }
      def words = @words.map { |mark| [T.must(@bars[mark.index]).start + mark.offset, mark.name] }

      # The first verse of the first voice that sings: each syllable, and when, in quarter notes.
      T::Sig::WithoutRuntime.sig { returns(T::Array[[Rational, String]]) }
      def verse
        (@verse || []).map { |mark| [T.must(@bars[mark.index]).start + mark.offset, mark.name] }
      end

      # The part that has the words.
      T::Sig::WithoutRuntime.sig { returns(T.nilable(String)) }
      attr_reader :singer

      # Every part that has words.
      T::Sig::WithoutRuntime.sig { returns(T::Set[String]) }
      def singers = @singers || Set.new

      # When each tempo starts, in quarter notes, and its beats per minute.
      T::Sig::WithoutRuntime.sig { returns(T::Array[[Rational, Float]]) }
      def tempos
        @tempos.map { |mark| [T.must(@bars[mark.index]).start + mark.offset, mark.name.to_f] }
      end

      T::Sig::WithoutRuntime.sig { returns(Integer) }
      def written_shift = @written_shift + (@octave_down ? OCTAVE : 0)

      # Whether it looks like guitar music that sounds an octave lower than it says.
      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def guitar_page? = GuitarPage.new(@document, @raw).guitar?

      # guitar says whether it is guitar music, and with nil it is looked for.
      T::Sig::WithoutRuntime.sig { params(path: String, guitar: T.nilable(T::Boolean)).void }
      def initialize(path, guitar:)
        @document = T.let(self.class.parse(path), REXML::Document)
        @octave_declared = T.let(false, T::Boolean)
        @treble = T.let(false, T::Boolean)
        @written_shift = T.let(0, Integer)
        @raw = T.let([], T::Array[RawNote])
        @marks = T.let([], T::Array[Mark])
        @words = T.let([], T::Array[Mark])
        @tempos = T.let([], T::Array[Mark])
        @lengths = T.let(Hash.new(0r), T::Hash[Integer, Rational])
        @numbers = T.let({}, T::Hash[Integer, String])
        @settings = T.let({}, T::Hash[Integer, Setting])

        read(path)

        @octave_down = T.let(guitar.nil? ? guitar_page? : guitar && written_high?, T::Boolean)
        @bars = T.let(build_bars, T::Array[Bar])
        @notes = T.let(join_ties, T::Array[Note])
      end

      # The same music with its measures in another order, such as with its repeats written out. Ties hold from
      # each measure to the one that follows it there.
      T::Sig::WithoutRuntime.sig { params(order: T::Array[Integer]).returns(Reader) }
      def in_order(order) = dup.tap { |copy| copy.reorder(order) }

      protected

      T::Sig::WithoutRuntime.sig { params(order: T::Array[Integer]).void }
      def reorder(order)
        @marks = moved(@marks, order:, lasting: -> (name) { Songs::Dynamics::USUAL.key?(name) })
        @tempos = moved(@tempos, order:, lasting: -> (_) { true })
        @words = moved(@words, order:)
        @hairpin_ends = moved(hairpin_ends, order:)
        @verse = moved(@verse, order:) if @verse
        raw = @raw.group_by(&:index)
        @raw = order.each_with_index.flat_map { |from, index|
          raw.fetch(from, []).map { |note| note.in_measure(index) }
        }
        # A measure keeps its length, its number and its meter wherever it goes.
        @lengths = order.each_with_index.to_h { |from, index| [index, T.must(@lengths[from])] }
        @numbers = order.each_with_index.to_h { |from, index| [index, @numbers.fetch(from)] }
        @settings = order.each_with_index.to_h { |from, index| [index, @settings.fetch(from)] }
        @bars = build_bars
        @notes = join_ties
      end

      private

      # Where each hairpin starts and stops.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Mark]) }
      def hairpin_ends = @hairpin_ends ||= T.let([], T.nilable(T::Array[Mark]))

      # Marks in another order of the measures. Going back, the tempo and the loudness are again what they were
      # there. lasting says which marks stay in force until the next.
      T::Sig::WithoutRuntime.sig do
        params(
          marks: T::Array[Mark],
          order: T::Array[Integer],
          lasting: T.nilable(T.proc.params(name: String).returns(T::Boolean))
        )
          .returns(T::Array[Mark])
      end
      def moved(marks, order:, lasting: nil)
        here = marks.group_by(&:index)
        before = T.let(nil, T.nilable(Integer))
        order.each_with_index.flat_map do |from, index|
          back = before.nil? ? from.positive? : from <= before
          before = from
          found = here.fetch(from, [])
          again = in_force(marks, index: from, lasting:) if back && lasting && found.none? { |mark| mark.offset.zero? }
          [*again&.with(offset: 0r), *found].map { |mark| mark.with(index:) }
        end
      end

      # The last mark before a measure that still counts there.
      T::Sig::WithoutRuntime.sig do
        params(marks: T::Array[Mark], index: Integer, lasting: T.proc.params(name: String).returns(T::Boolean))
          .returns(T.nilable(Mark))
      end
      def in_force(marks, index:, lasting:)
        earlier = marks.select { |mark| mark.index < index && lasting.call(mark.name) }
        earlier.max_by.with_index { |mark, place| [mark.index, mark.offset, place] }
      end

      T::Sig::WithoutRuntime.sig { params(path: String).void }
      def read(path)
        @document.root.get_elements("part").each { |part| read_part(part) }
        raise Error, "#{path}: no notes found" if @raw.empty?

        length = @lengths.values.sum(0r)
        return if length * BEAT <= Songs::Measure::LONGEST

        raise Error, "#{path}: says that it lasts for #{length.ceil} quarter notes"
      end

      T::Sig::WithoutRuntime.sig { params(part: REXML::Element).void }
      def read_part(part)
        setting = Setting.new
        children(part, name: "measure").each_with_index do |measure, index|
          read_measure(measure, index:, part: part.attributes["id"].to_s, setting:)
          @numbers[index] ||= measure.attributes["number"] || (index + 1).to_s
          @settings[index] ||= setting.dup
        end
      end

      # What is printed over the notes, and how fast they go.
      T::Sig::WithoutRuntime.sig {
        params(element: REXML::Element, index: Integer, offset: Rational, part: String).void
      }
      def read_marks(element, index:, offset:, part:)
        if element.name == "direction"
          read_dynamic(element, index:, offset:)
          read_words(element, index:, offset:)
          read_hairpins(element, index:, offset:, part:)
        end

        read_tempo(element, index:, offset:) if %w[direction sound].include?(element.name)
      end

      T::Sig::WithoutRuntime.sig { params(direction: REXML::Element, index: Integer, offset: Rational).void }
      def read_dynamic(direction, index:, offset:)
        printed = direction.elements["direction-type/dynamics/*"] or return

        @marks << Mark.new(index:, offset:, name: printed.name)
      end

      T::Sig::WithoutRuntime.sig { params(direction: REXML::Element, index: Integer, offset: Rational).void }
      def read_words(direction, index:, offset:)
        said = direction.get_elements("direction-type/words").map { |words| words.text.to_s }
        name = said.join(" ").squeeze(" ").strip
        @words << Mark.new(index:, offset:, name:) unless name.empty?
      end

      T::Sig::WithoutRuntime.sig {
        params(direction: REXML::Element, index: Integer, offset: Rational, part: String).void
      }
      def read_hairpins(direction, index:, offset:, part:)
        direction.get_elements("direction-type/wedge").each do |wedge|
          name = wedge.attributes["type"].to_s
          next unless name == Songs::Loudness::STOP || Songs::Loudness::WAYS.key?(name)

          hairpin_ends << Mark.new(index:, offset:, name:, line: "#{part} #{wedge.attributes["number"]}")
        end
      end

      # A tempo is on a direction, or stands alone in the measure.
      T::Sig::WithoutRuntime.sig { params(element: REXML::Element, index: Integer, offset: Rational).void }
      def read_tempo(element, index:, offset:)
        sound = element.name == "sound" ? element : element.elements["sound"]
        tempo = sound&.attributes&.[]("tempo") or return
        # A tempo of 0, or an empty one, says nothing.
        return unless tempo.to_f.positive?

        @tempos << Mark.new(index:, offset:, name: tempo)
      end

      # Walks through a measure, keeping track of where in it we are.
      T::Sig::WithoutRuntime.sig {
        params(measure: REXML::Element, index: Integer, part: String, setting: Setting).void
      }
      def read_measure(measure, index:, part:, setting:)
        position = previous = 0r
        measure.each_element do |element|
          length = Rational(number(element, name: "duration") || 0, setting.divisions)
          # Some files go back further than the measure goes.
          position = [position + length * STEPS.fetch(element.name, 0), 0r].max
          read_attributes(element, setting:) if element.name == "attributes"
          read_marks(element, index:, offset: position, part:)
          if element.name == "note" && !child(element, name: "grace")
            previous = position unless child(element, name: "chord")
            position = [position, previous + length].max if previous == position
            read_note(element, setting:, index:, part:, offset: previous, duration: length)
          end

          @lengths[index] = [T.must(@lengths[index]), position].max
        end
      end

      T::Sig::WithoutRuntime.sig { params(element: REXML::Element, setting: Setting).void }
      def read_attributes(element, setting:)
        setting.divisions = number(element, name: "divisions") || setting.divisions
        raise Error, "The score divides a quarter note into nothing" unless setting.divisions.positive?

        read_transpose(child(element, name: "transpose"), setting:)
        children(element, name: "clef").each { |clef| read_clef(clef) }
        time = child(element, name: "time")
        read_time(time, setting:) if time && child(time, name: "beats")
        key = child(element, name: "key")
        setting.fifths = number(key, name: "fifths") || setting.fifths if key
      end

      T::Sig::WithoutRuntime.sig { params(clef: REXML::Element).void }
      def read_clef(clef)
        @octave_declared ||= (number(clef, name: "clef-octave-change") || 0) != 0
        @treble ||= text(clef, name: "sign") == "G"
      end

      # Some meters add up, such as 3+2 beats.
      T::Sig::WithoutRuntime.sig { params(time: REXML::Element, setting: Setting).void }
      def read_time(time, setting:)
        setting.beats = text(time, name: "beats").to_s.split("+").sum(&:to_i)
        setting.beat_type = number(time, name: "beat-type") || 0
        return if Songs::Measure.possible?(setting.beats, setting.beat_type)

        raise Error, "The score has a meter that is no meter, #{setting.beats}/#{setting.beat_type}"
      end

      T::Sig::WithoutRuntime.sig { params(transpose: T.nilable(REXML::Element), setting: Setting).void }
      def read_transpose(transpose, setting:)
        return unless transpose

        setting.shift = (number(transpose, name: "chromatic") || 0) +
          OCTAVE *
          (number(transpose, name: "octave-change") || 0)
        @octave_declared ||= !setting.shift.zero?
        @written_shift = -setting.shift
      end

      T::Sig::WithoutRuntime.sig do
        params(
          element: REXML::Element,
          setting: Setting,
          index: Integer,
          part: String,
          offset: Rational,
          duration: Rational
        )
          .void
      end
      def read_note(element, setting:, index:, part:, offset:, duration:)
        read_syllable(element, index:, part:, offset:)
        written = child(element, name: "pitch") or return

        @raw <<
          RawNote.new(
            pitch: read_pitch(written, shift: setting.shift),
            index:,
            offset:,
            duration:,
            part:,
            staff: text(element, name: "staff") || "1",
            voice: text(element, name: "voice") || "1",
            ties: children(element, name: "tie").map { |tie| tie.attributes["type"].to_s },
            slurred: slurred?(element)
          )
      end

      # Only where a score says so by name. A plain arc may be a phrase, a bow or a tie.
      T::Sig::WithoutRuntime.sig { params(element: REXML::Element).returns(T::Boolean) }
      def slurred?(element)
        techniques = children(element, name: "notations").flat_map { |notations|
          children(notations, name: "technical")
        }
        techniques.flat_map(&:to_a).grep(REXML::Element).any? { |one|
          SLURS.include?(one.name) && one.attributes["type"] == "stop"
        }
      end

      T::Sig::WithoutRuntime.sig {
        params(element: REXML::Element, index: Integer, part: String, offset: Rational).void
      }
      def read_syllable(element, index:, part:, offset:)
        lyric = child(element, name: "lyric") or return
        (@singers ||= T.let(Set.new, T.nilable(T::Set[String]))) << part
        return unless (@singer ||= T.let(part, T.nilable(String))) == part

        name = children(lyric, name: "text").map { |said| said.text.to_s }.join(" ").strip
        (@verse ||= T.let([], T.nilable(T::Array[Mark]))) << Mark.new(index:, offset:, name:) unless name.empty?
      end

      T::Sig::WithoutRuntime.sig { params(element: REXML::Element, shift: Integer).returns(Theory::Pitch) }
      def read_pitch(element, shift:)
        step, octave = text(element, name: "step").to_s, number(element, name: "octave")
        unless SEMITONES.key?(step) && octave
          raise Error, "The score has a note that is no note, #{[step, octave].join}"
        end

        alter = number(element, name: "alter") || 0
        midi = SEMITONES.fetch(step) +
          alter +
          OCTAVE *
          (octave + 1) +
          shift
        return Theory::Pitch.at(midi) unless (shift % OCTAVE).zero?

        Theory::Pitch.new(midi:, fifths: Theory::Fifths.parse(step) + Theory::SHARP * alter)
      end

      T::Sig::WithoutRuntime.sig { returns(T::Array[Bar]) }
      def build_bars
        start = 0r
        @settings.sort.map do |index, setting|
          length = even_length(T.must(@lengths[index]), setting:)
          bar = Bar.new(
            index:,
            number: T.must(@numbers[index]),
            start:,
            length:,
            beats: setting.beats,
            beat_type: setting.beat_type,
            fifths: setting.fifths
          )
          start += length
          bar
        end
      end

      # A measure that is only a hair longer or shorter than its meter is as long as its meter. Seven notes in the time
      # of four don't add up in every file, and then all the barlines after them come before the beat.
      T::Sig::WithoutRuntime.sig { params(length: Rational, setting: Setting).returns(Rational) }
      def even_length(length, setting:)
        full = Rational(Bar::QUARTERS_IN_WHOLE * setting.beats, setting.beat_type)
        (length - full).abs < HAIR ? full : length
      end

      # Whether this looks like guitar music on a treble clef that doesn't say it
      # sounds an octave lower.
      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def written_high?
        @treble &&
          !@octave_declared &&
          T.must(@raw.map { |raw| raw.pitch.midi }.min) >= LOWEST_WRITTEN_NOTE
      end

      # Notes tied together become one long note.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Note]) }
      def join_ties
        # Where the first note of each tie is.
        open = T.let({}, T::Hash[[String, Integer], Integer])
        joined = T.let([], T::Array[Note])
        @raw.sort_by { |raw| [raw.index, raw.offset, raw.pitch.midi] }.each do |raw|
          name = [raw.part, raw.pitch.midi]
          note = note_from(raw)
          place = open[name] if raw.ties.include?("stop")
          if place && T.must(joined[place]).finish == note.onset
            joined[place] = T.must(joined[place]).extended(by: raw.duration)
            open.delete(name) unless raw.ties.include?("start")
          else
            joined << note
            open[name] = joined.size - 1 if raw.ties.include?("start")
          end
        end

        joined
      end

      T::Sig::WithoutRuntime.sig { params(raw: RawNote).returns(Note) }
      def note_from(raw)
        bar = T.must(@bars[raw.index])
        pitch = raw.pitch
        pitch = Theory::Pitch.new(midi: pitch.midi - OCTAVE, fifths: pitch.fifths) if @octave_down
        Note.new(
          pitch:,
          onset: bar.start + raw.offset,
          duration: raw.duration,
          bar:,
          part: raw.part,
          staff: raw.staff,
          voice: raw.voice,
          slurred: raw.slurred
        )
      end

      # REXML's own lookup parses an XPath each time, which is slow over thousands of notes.
      T::Sig::WithoutRuntime.sig { params(element: REXML::Element, name: String).returns(T::Array[REXML::Element]) }
      def children(element, name:)
        element.children.grep(REXML::Element).select { |child| child.name == name }
      end

      T::Sig::WithoutRuntime.sig { params(element: REXML::Element, name: String).returns(T.nilable(REXML::Element)) }
      def child(element, name:)
        element.children.find { |child| child.is_a?(REXML::Element) && child.name == name }
      end

      T::Sig::WithoutRuntime.sig { params(element: REXML::Element, name: String).returns(T.nilable(String)) }
      def text(element, name:) = child(element, name:)&.text

      T::Sig::WithoutRuntime.sig { params(element: REXML::Element, name: String).returns(T.nilable(Integer)) }
      def number(element, name:) = text(element, name:)&.to_f&.round
    end
  end
end
