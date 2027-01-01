# typed: strict
# frozen_string_literal: true

module Mertz
  module Tabs
    # Writes a tab as MusicXML, with string and fret on every note.
    #
    # Guitar music is written in voices: the upper line and the bass, and the tune in
    # one of its own when we know which notes it is, so it can be held.
    class Engraver
      extend T::Sig

      MUSICXML_VERSION = "3.1"

      # What made the file.
      MADE_BY = T.let("Mertz #{VERSION}", String)

      # Nylon strings, as MIDI numbers instruments.
      ACOUSTIC_GUITAR = 25
      LOUDNESS = T.let(
        {
          "ppp" => 20,
          "pp" => 35,
          "p" => 50,
          "mp" => 65,
          "mf" => 80,
          "f" => 100,
          "ff" => 120,
          "fff" => 127
        }.freeze,
        T::Hash[String, Integer]
      )

      # What some programs print over the arc.
      SLUR_LETTERS = T.let({Tab::HAMMER_ON => "H", Tab::PULL_OFF => "P"}.freeze, T::Hash[String, String])

      # How exactly a tempo is written. A marker over the staff has a whole number.
      TEMPO_DECIMALS = 2

      # Which notes belong to the bass voice.
      # G3, the open third string
      BASS_BELOW = 55

      # The lowest note of a chord may be higher.
      BASS_CHORD_BELOW = 60
      BASS_UNDER_TUNE_BELOW = 53

      # Notes struck together in one voice.
      class Chord < T::Struct
        const :start, Integer
        const :stop, Integer
        const :places, T::Array[Guitar::Place]
      end

      T::Sig::WithoutRuntime.sig { params(tab: Tab).void }
      def initialize(tab)
        @tab = tab
        @arcs = T.let(Arcs.new(tab), Arcs)
        @ends = T.let(tab.steps.to_h { |step| [step.tick, step.ends] }, T::Hash[Integer, T::Hash[Integer, Integer]])
        @voices = T.let(
          tab.markings.lead.empty? ? two_voices : three_voices,
          T::Array[T::Array[Chord]]
        )
        @cues = T.let(cues_of(tab), T::Array[Cue])
        @document = T.let(Scores::MusicXml.document, REXML::Document)
      end

      T::Sig::WithoutRuntime.sig { returns(String) }
      def to_s
        write_score if @document.root.nil?
        @document.to_s
      end

      private

      # --- voices ------------------------------------------------------------------

      T::Sig::WithoutRuntime.sig { returns(T::Array[T::Array[Chord]]) }
      def two_voices
        upper = T.let([], T::Array[Chord])
        bass = T.let([], T::Array[Chord])
        @tab.steps.each_with_index do |step, index|
          low, *rest = step.shape.places.sort
          pitch = T.must(low).first
          if pitch < BASS_BELOW || (rest.any? && pitch < BASS_CHORD_BELOW)
            bass << Chord.new(start: step.tick, stop: step.ends.fetch(pitch), places: [T.must(low)])
            upper << chord(rest, index:) if rest.any?
          else
            upper << chord([T.must(low), *rest], index:)
          end
        end

        [clip(upper), clip(bass)]
      end

      T::Sig::WithoutRuntime.sig { returns(T::Array[T::Array[Chord]]) }
      def three_voices
        voices = @tab.steps.each_with_index.map do |step, index|
          tune, bass, middle = split(step)
          [tune, middle, bass].map { |places| chord(places, index:) if places.any? }
        end

        voices.transpose.map(&:compact).reject(&:empty?).map { |voice| clip(voice) }
      end

      # The notes of the tune, the bass and what lies between, in that order.
      T::Sig::WithoutRuntime.sig {
        params(step: Guitar::Step).returns([T::Array[Guitar::Place], T::Array[Guitar::Place], T::Array[Guitar::Place]])
      }
      def split(step)
        places = step.shape.places.sort
        sung = @tab.markings.lead[step.tick]
        tune = [places.find { |pitch, _, _| pitch == sung } || places.last].compact if sung
        places -= tune || []
        bass = places.first(1).select { |pitch, _, _| pitch < BASS_UNDER_TUNE_BELOW }
        [tune || [], bass, places - bass]
      end

      # A chord is written as one length, so it ends where one of its strings is reused.
      T::Sig::WithoutRuntime.sig { params(places: T::Array[Guitar::Place], index: Integer).returns(Chord) }
      def chord(places, index:)
        step = T.must(@tab.steps[index])
        strings = places.map { |_, string, _| string }
        stop = T.must(places.map { |pitch, _, _| step.ends.fetch(pitch) }.max)
        reused = @tab.steps.drop(index + 1).take_while { |later| later.tick < stop }.find { |later|
          later.shape.strings.intersect?(strings)
        }
        Chord.new(start: step.tick, stop: reused ? reused.tick : stop, places:)
      end

      # Within a voice, each chord ends where the next one starts.
      T::Sig::WithoutRuntime.sig { params(voice: T::Array[Chord]).returns(T::Array[Chord]) }
      def clip(voice)
        voice.zip(voice.drop(1)).map do |chord, following|
          stop = following ? [chord.stop, following.start].min : chord.stop
          Chord.new(start: chord.start, stop:, places: chord.places)
        end
      end

      # --- the document ------------------------------------------------------------

      T::Sig::WithoutRuntime.sig { void }
      def write_score
        root = add(@document, "score-partwise", attributes: {"version" => MUSICXML_VERSION})
        break_line(root)
        add(add(root, "work"), "work-title", @tab.title)
        add(add(add(root, "identification"), "encoding"), "software", MADE_BY)
        break_line(root)
        write_part_list(root)
        break_line(root)
        part = add(root, "part", attributes: {"id" => "P1"})
        break_line(part)
        previous = T.let(nil, T.nilable(Songs::Measure))
        @tab.measures.each do |measure|
          write_measure(part, measure:, previous:)
          break_line(part)
          previous = measure
        end
      end

      T::Sig::WithoutRuntime.sig do
        params(
          parent: REXML::Element,
          name: String,
          value: Scores::MusicXml::Text,
          attributes: T::Hash[String, String]
        )
          .returns(REXML::Element)
      end
      def add(parent, name, value = nil, attributes: {})
        Scores::MusicXml.add(parent, name:, value:, attributes:)
      end

      # Keeps the file readable, and changes to it easy to compare.
      T::Sig::WithoutRuntime.sig { params(element: REXML::Element).void }
      def break_line(element)
        element.add(REXML::Text.new("\n"))
      end

      T::Sig::WithoutRuntime.sig { params(root: REXML::Element).void }
      def write_part_list(root)
        part = add(add(root, "part-list"), "score-part", attributes: {"id" => "P1"})
        add(part, "part-name", "Guitar")
        instrument = add(part, "midi-instrument", attributes: {"id" => "P1-I1"})
        add(instrument, "midi-program", ACOUSTIC_GUITAR)
      end

      # --- measures ----------------------------------------------------------------

      # A measure numbered 0 is a pickup, which MusicXML calls implicit.
      T::Sig::WithoutRuntime.sig {
        params(part: REXML::Element, measure: Songs::Measure, previous: T.nilable(Songs::Measure)).void
      }
      def write_measure(part, measure:, previous:)
        element = add(part, "measure", attributes: {"number" => measure.number.to_s})
        element.add_attribute("implicit", "yes") if measure.number.zero?
        break_line(element)
        if previous.nil?
          write_opening(element, measure:)
          write_tempo(element, change: T.must(@tab.clock.tempos.first))
        elsif !same_meter?(measure, previous)
          write_meter(add(element, "attributes"), measure:)
          break_line(element)
        end

        @voices.each_with_index do |voice, index|
          back_up(element, by: measure.length) if index.positive?
          write_voice(element, voice:, number: index + 1, measure:)
        end
      end

      T::Sig::WithoutRuntime.sig { params(one: Songs::Measure, other: Songs::Measure).returns(T::Boolean) }
      def same_meter?(one, other)
        one.beats == other.beats && one.beat_type == other.beat_type
      end

      # Key, meter, clef and tuning.
      T::Sig::WithoutRuntime.sig { params(element: REXML::Element, measure: Songs::Measure).void }
      def write_opening(element, measure:)
        attributes = add(element, "attributes")
        add(attributes, "divisions", BEAT)
        add(add(attributes, "key"), "fifths", @tab.key)
        write_meter(attributes, measure:)
        clef = add(attributes, "clef")
        add(clef, "sign", "G")
        add(clef, "line", 2)
        add(clef, "clef-octave-change", -1)
        write_tuning(add(attributes, "staff-details"))
        break_line(element)
      end

      T::Sig::WithoutRuntime.sig { params(attributes: REXML::Element, measure: Songs::Measure).void }
      def write_meter(attributes, measure:)
        time = add(attributes, "time")
        add(time, "beats", measure.beats)
        add(time, "beat-type", measure.beat_type)
      end

      T::Sig::WithoutRuntime.sig { params(details: REXML::Element).void }
      def write_tuning(details)
        add(details, "staff-lines", @tab.tuning.size)
        @tab.tuning.each_with_index do |pitch, index|
          name = Theory::Semitones.note_name(pitch)
          string = add(details, "staff-tuning", attributes: {"line" => (index + 1).to_s})
          add(string, "tuning-step", name[0])
          add(string, "tuning-alter", 1) if name.include?("#")
          add(string, "tuning-octave", name[-1])
        end

        add(details, "capo", @tab.result.capo) if @tab.result.capo.positive?
      end

      # Guitar Pro only reads a tempo that comes with words, so these are blank. The marker
      # is a direction of its own.
      T::Sig::WithoutRuntime.sig { params(element: REXML::Element, change: Songs::Tempos::Change).void }
      def write_tempo(element, change:)
        speed = change.last.round(TEMPO_DECIMALS).to_s.delete_suffix(".0")
        write_metronome(element, speed: change.last.round(half: :even).to_s) if @tab.tempo_marks.include?(change)
        direction = add(element, "direction")
        add(add(direction, "direction-type"), "words", " ")
        add(direction, "sound", attributes: {"tempo" => speed})
        break_line(element)
      end

      T::Sig::WithoutRuntime.sig { params(element: REXML::Element, speed: String).void }
      def write_metronome(element, speed:)
        direction = add(element, "direction", attributes: {"placement" => "above"})
        metronome = add(add(direction, "direction-type"), "metronome")
        add(metronome, "beat-unit", "quarter")
        add(metronome, "per-minute", speed)
      end

      # The first voice carries the tempos, apart from the one that opens the piece.
      T::Sig::WithoutRuntime.sig {
        params(measure: Songs::Measure, voice: Integer).returns(T::Array[Songs::Tempos::Change])
      }
      def tempos_in(measure, voice:)
        return [] if voice > 1

        @tab.clock.tempos.drop(1).select { |tick, _| measure.include?(tick.round) }
      end

      # Goes back to the start of the measure, for the next voice.
      T::Sig::WithoutRuntime.sig { params(element: REXML::Element, by: Integer).void }
      def back_up(element, by:)
        add(add(element, "backup"), "duration", by)
        break_line(element)
      end

      # --- notes -------------------------------------------------------------------

      T::Sig::WithoutRuntime.sig do
        params(
          element: REXML::Element,
          voice: T::Array[Chord],
          number: Integer,
          measure: Songs::Measure
        )
          .void
      end
      def write_voice(element, voice:, number:, measure:)
        cues = cues_in(measure, voice: number)
        tempos = tempos_in(measure, voice: number)
        cursor = measure.start
        chords = voice.select { |chord| chord.stop > measure.start && chord.start < measure.stop }
        chords.each do |chord|
          from = [chord.start, measure.start].max
          to = [chord.stop, measure.stop].min
          write_rest(element, from: cursor, to: from, voice: number)
          cues, tempos = write_due(element, cues:, tempos:, voice: number, upto: from)
          write_chord(element, chord:, from:, to:, voice: number)
          cursor = to
        end

        # What comes after the last note of the measure goes over the rest there.
        cues.each { |cue| write_cue(element, cue:, voice: number) }
        write_rest(element, from: cursor, to: measure.stop, voice: number)
        write_tempos(element, changes: tempos, upto: measure.stop)
      end

      # Writes what is due, and returns the rest. Guitar Pro keeps the last words on a beat,
      # so the blank ones of a tempo go first.
      T::Sig::WithoutRuntime.sig do
        params(
          element: REXML::Element,
          cues: T::Array[Cue],
          tempos: T::Array[Songs::Tempos::Change],
          voice: Integer,
          upto: Integer
        )
          .returns([T::Array[Cue], T::Array[Songs::Tempos::Change]])
      end
      def write_due(element, cues:, tempos:, voice:, upto:)
        later = write_tempos(element, changes: tempos, upto:)
        [write_cues(element, cues:, voice:, upto:), later]
      end

      # Writes the cues that are due, and returns the others.
      T::Sig::WithoutRuntime.sig do
        params(
          element: REXML::Element,
          cues: T::Array[Cue],
          voice: Integer,
          upto: Integer
        )
          .returns(T::Array[Cue])
      end
      def write_cues(element, cues:, voice:, upto:)
        due, others = cues.partition { |cue| cue_tick(cue, voice:) <= upto }
        due.each { |cue| write_cue(element, cue:, voice:) }
        others
      end

      # Writes the changes that are due, and returns the others.
      T::Sig::WithoutRuntime.sig do
        params(element: REXML::Element, changes: T::Array[Songs::Tempos::Change], upto: Integer)
          .returns(T::Array[Songs::Tempos::Change])
      end
      def write_tempos(element, changes:, upto:)
        due, others = changes.partition { |tick, _| tick.round <= upto }
        # The others are over before a note is struck.
        heard = due.select { |change| change == due.last || @tab.tempo_marks.include?(change) }
        heard.each { |change| write_tempo(element, change:) }
        others
      end

      # Rests in the lower voices are hidden, since the voices share a staff.
      T::Sig::WithoutRuntime.sig { params(element: REXML::Element, from: Integer, to: Integer, voice: Integer).void }
      def write_rest(element, from:, to:, voice:)
        NoteValue.split(from, to, grids: @tab.grids).each do |value|
          note = add(element, "note")
          note.add_attribute("print-object", "no") if voice > 1
          add(note, "rest")
          add(note, "duration", value.length)
          add(note, "voice", voice)
          write_type(note, value:)
          break_line(element)
        end
      end

      T::Sig::WithoutRuntime.sig do
        params(
          element: REXML::Element,
          chord: Chord,
          from: Integer,
          to: Integer,
          voice: Integer
        )
          .void
      end
      def write_chord(element, chord:, from:, to:, voice:)
        tick = from
        NoteValue.split(from, to, grids: @tab.grids).each do |value|
          ties = []
          ties << "stop" if tick > chord.start
          tick += value.length
          ties << "start" if tick < chord.stop
          chord.places.each_with_index do |place, index|
            note = add(element, "note")
            add(note, "chord") if index.positive?
            write_note(note, place:, chord:, value:, ties:, voice:)
            break_line(element)
          end
        end
      end

      T::Sig::WithoutRuntime.sig do
        params(
          note: REXML::Element,
          place: Guitar::Place,
          chord: Chord,
          value: NoteValue,
          ties: T::Array[String],
          voice: Integer
        )
          .void
      end
      def write_note(note, place:, chord:, value:, ties:, voice:)
        write_release(note, pitch: place.first, chord:) unless ties.include?("start")
        write_pitch(add(note, "pitch"), pitch: place.first)
        add(note, "duration", value.length)
        ties.each { |type| add(note, "tie", attributes: {"type" => type}) }
        add(note, "voice", voice)
        write_type(note, value:)
        add(note, "stem", voice == 1 ? "up" : "down")

        notations = add(note, "notations")
        ties.each { |type| add(notations, "tied", attributes: {"type" => type}) }
        write_slurs(notations, place:, tick: chord.start) unless ties.include?("stop")
        technical = notations.elements["technical"] || add(notations, "technical")
        write_fingers(technical, place:, start: chord.start) unless ties.include?("stop")
        add(technical, "string", Guitar::STRINGS - place[1])
        add(technical, "fret", place[2])
        write_harmonic(technical, place:) if @tab.harmonic?(place, tick: chord.start)
      end

      # An arc for each slur that stops or starts at a note, and the technique that it stands for.
      T::Sig::WithoutRuntime.sig { params(notations: REXML::Element, place: Guitar::Place, tick: Integer).void }
      def write_slurs(notations, place:, tick:)
        slurs = @arcs.at(place, tick:)
        return if slurs.empty?

        slurs.each { |type, _| add(notations, "slur", attributes: {"type" => type}) }
        technical = add(notations, "technical")
        slurs.each { |type, name| add(technical, name, SLUR_LETTERS[name], attributes: {"type" => type}) }
      end

      # How much longer a note rings than it is written, or how much shorter. The notes of a voice take turns on the
      # page, though the strings go on.
      T::Sig::WithoutRuntime.sig { params(note: REXML::Element, pitch: Integer, chord: Chord).void }
      def write_release(note, pitch:, chord:)
        more = @ends.fetch(chord.start).fetch(pitch) - chord.stop
        note.add_attribute("release", more.to_s) unless more.zero?
      end

      # Which finger frets a note, and which one plucks it.
      T::Sig::WithoutRuntime.sig { params(technical: REXML::Element, place: Guitar::Place, start: Integer).void }
      def write_fingers(technical, place:, start:)
        string = place[1]
        fretting = @tab.shapes[start]&.fingers&.[](string)
        add(technical, "fingering", fretting) if fretting
        plucking = @tab.plucks[start]
        add(technical, "pluck", plucking.finger(string)) if plucking && plucking.grasp.key?(string)
      end

      T::Sig::WithoutRuntime.sig { params(technical: REXML::Element, place: Guitar::Place).void }
      def write_harmonic(technical, place:)
        artificial = Arranging::Finishing::Harmonics.artificial?(place, open: T.must(@tab.tuning[place[1]]))
        add(add(technical, "harmonic"), artificial ? "artificial" : "natural")
      end

      # The name of a note value, with its dot or triplet.
      T::Sig::WithoutRuntime.sig { params(note: REXML::Element, value: NoteValue).void }
      def write_type(note, value:)
        add(note, "type", value.name)
        add(note, "dot") if value.dotted
        return unless value.triplet

        triplet = add(note, "time-modification")
        add(triplet, "actual-notes", NoteValue::NOTES_IN_TRIPLET)
        add(triplet, "normal-notes", NoteValue::NOTES_REPLACED)
      end

      # The clef already says "sounds an octave lower", so this is the sounding pitch.
      T::Sig::WithoutRuntime.sig { params(element: REXML::Element, pitch: Integer).void }
      def write_pitch(element, pitch:)
        names = @tab.key.negative? ? Theory::Semitones::FLATS : Theory::Semitones::SHARPS
        name = T.must(names[pitch % OCTAVE])
        alter = Theory::Fifths.accidentals(name[1..].to_s)
        add(element, "step", name[0])
        add(element, "alter", alter) unless alter.zero?
        add(element, "octave", pitch / OCTAVE - 1)
      end

      # --- dynamics and words ------------------------------------------------------

      T::Sig::WithoutRuntime.sig { params(measure: Songs::Measure, voice: Integer).returns(T::Array[Cue]) }
      def cues_in(measure, voice:)
        @cues.select { |cue| measure.include?(cue_tick(cue, voice:)) }
      end

      # Every hairpin has a stop, or no program can draw it.
      T::Sig::WithoutRuntime.sig { params(tab: Tab).returns(T::Array[Cue]) }
      def cues_of(tab)
        finish = T.must(tab.measures.last).stop
        hairpins = Songs::Loudness.paired(tab.markings.hairpins, finish:).flat_map { |swell|
          # Still inside the last measure.
          stop = [swell.stop, finish - 1].min
          [
            Cue.new(tick: swell.start, hairpin: Songs::Loudness::WAYS.key(swell.way)),
            Cue.new(tick: stop, hairpin: Songs::Loudness::STOP)
          ]
        }
        others = tab.markings.cues.reject(&:hairpin)
        Common::Sorting.stable_sort_by([*others, *hairpins], &:tick)
      end

      # Guitar Pro pulls a dynamic in the middle of a measure back to the barline in
      # the lower voices, so those voices take it at the next one.
      T::Sig::WithoutRuntime.sig { params(cue: Cue, voice: Integer).returns(Integer) }
      def cue_tick(cue, voice:)
        return cue.tick if voice == 1

        around = Songs::Measure.at(@tab.measures, tick: cue.tick)
        cue.tick == around.start ? cue.tick : around.stop
      end

      # One direction each: Guitar Pro misplaces a dynamic that shares one with words.
      # Words and hairpins are only printed once, over the first voice.
      T::Sig::WithoutRuntime.sig { params(element: REXML::Element, cue: Cue, voice: Integer).void }
      def write_cue(element, cue:, voice:)
        write_dynamic(element, cue:, voice:)
        if voice == 1
          write_words(element, cue:)
          write_hairpin(element, cue:)
        end

        break_line(element)
      end

      T::Sig::WithoutRuntime.sig { params(element: REXML::Element, cue: Cue, voice: Integer).void }
      def write_dynamic(element, cue:, voice:)
        dynamic = cue.dynamic
        return unless dynamic

        direction = add(element, "direction", attributes: {"placement" => "below"})
        add(add(add(direction, "direction-type"), "dynamics"), dynamic)
        add(direction, "voice", voice)
        add(direction, "sound", attributes: {"dynamics" => LOUDNESS.fetch(dynamic).to_s})
      end

      T::Sig::WithoutRuntime.sig { params(element: REXML::Element, cue: Cue).void }
      def write_words(element, cue:)
        return unless cue.words

        direction = add(element, "direction", attributes: {"placement" => "above"})
        style = {"font-style" => "italic"}
        add(add(direction, "direction-type"), "words", cue.words, attributes: style)
        add(direction, "voice", 1)
      end

      T::Sig::WithoutRuntime.sig { params(element: REXML::Element, cue: Cue).void }
      def write_hairpin(element, cue:)
        hairpin = cue.hairpin
        return unless hairpin

        direction = add(element, "direction", attributes: {"placement" => "below"})
        add(add(direction, "direction-type"), "wedge", attributes: {"type" => hairpin})
        add(direction, "voice", 1)
      end
    end
  end
end
