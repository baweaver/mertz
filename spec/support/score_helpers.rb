# typed: false
# frozen_string_literal: true

# Short ways to write down music for the harmony specs.
module ScoreHelpers
  FIXTURES = File.expand_path("../fixtures", __dir__)
  # Of a quarter note.
  DIVISIONS = 4
  ALTERS = {"#" => 1, "b" => -1}.freeze

  def fixture(name) = File.join(FIXTURES, name)
  def chord(name) = Mertz::Theory::Chord.parse(name)
  def midis(names) = names.split.map { |name| Mertz::Theory::Pitch.parse(name).midi }
  def board = @board ||= Mertz::Guitar::Fretboard.new

  # Builds a one-part score. Each bar is a list of voices such as "C4:1 D4+F4:2 r:1",
  # with lengths in quarter notes. clef is a plain treble clef, or nothing.
  def score(*bars, fifths: 0, beats: 4, clef: false, guitar: false)
    document = Mertz::Scores::MusicXml.document
    part = document.add_element("score-partwise").add_element("part", "id" => "P1")
    bars.each_with_index do |voices, index|
      measure = part.add_element("measure", "number" => (index + 1).to_s)
      add_attributes(measure, fifths:, beats:, clef:) if index.zero?
      Array(voices).each_with_index do |line, voice|
        add(add(measure, "backup"), "duration", beats * DIVISIONS) if voice.positive?
        add_voice(measure, line, voice: voice + 1)
      end
    end

    in_folder do |folder|
      path = File.join(folder, "score.musicxml")
      File.write(path, document.to_s)
      Mertz::Scores::Score.new(path, guitar:)
    end
  end

  def in_folder(&) = Dir.mktmpdir(&)

  private

  def add(parent, name, value = nil) = Mertz::Scores::MusicXml.add(parent, name:, value:)

  def add_attributes(measure, fifths:, beats:, clef:)
    attributes = add(measure, "attributes")
    add(attributes, "divisions", DIVISIONS)
    add(add(attributes, "key"), "fifths", fifths)
    time = add(attributes, "time")
    add(time, "beats", beats)
    add(time, "beat-type", 4)
    return unless clef

    treble = add(attributes, "clef")
    add(treble, "sign", "G")
    add(treble, "line", 2)
  end

  def add_voice(measure, line, voice:)
    line.split.each do |token|
      names, length = token.split(":")
      names.split("+").each_with_index do |name, index|
        note = add(measure, "note")
        add(note, "chord") if index.positive?
        name == "r" ? add(note, "rest") : add_pitch(note, name)
        add(note, "duration", (length.to_r * DIVISIONS).to_i)
        add(note, "voice", voice)
      end
    end
  end

  def add_pitch(note, name)
    pitch = add(note, "pitch")
    add(pitch, "step", name[0])
    add(pitch, "alter", ALTERS.fetch(name[1], 0))
    add(pitch, "octave", name[-1])
  end
end
