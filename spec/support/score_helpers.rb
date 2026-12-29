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

  # A score as text, with a whole note in each measure, C4 in the first and a half step more in each that follows.
  # Each measure is what is printed in it: "|:", ":|", ":|3" for three times, "[1" and "1]" for a bracket, "segno"
  # and "coda" for the symbols, an element, or words.
  def signed(*measures, opening: "")
    first = "<attributes><divisions>1</divisions><time><beats>4</beats><beat-type>4</beat-type></time></attributes>"
    inside = measures.each_with_index.map { |signs, index|
      note = "<note><pitch>#{pitch_of(60 + index)}</pitch><duration>4</duration><voice>1</voice></note>"
      before, after = Array(signs).partition { |sign| sign.match?(/\A(\|:|\[|segno|coda)/) }
      "<measure number='#{index + 1}'>#{first + opening if index.zero?}#{before.map { |sign| sign_of(sign) }.join}" \
        "#{note}#{after.map { |sign| sign_of(sign) }.join}</measure>"
    }
    "<score-partwise version='3.1'><part-list><score-part id='P1'><part-name>x</part-name></score-part></part-list>" \
      "<part id='P1'>#{inside.join}</part></score-partwise>"
  end

  def score_from(text)
    in_folder do |folder|
      path = File.join(folder, "score.musicxml")
      File.write(path, text)
      Mertz::Scores::Score.new(path)
    end
  end

  def in_folder(&) = Dir.mktmpdir(&)

  private

  def pitch_of(midi)
    step, alter = [
      ["C", 0],
      ["C", 1],
      ["D", 0],
      ["D", 1],
      ["E", 0],
      ["F", 0],
      ["F", 1],
      ["G", 0],
      ["G", 1],
      ["A", 0],
      ["A", 1],
      ["B", 0]
    ][midi % 12]
    "<step>#{step}</step><alter>#{alter}</alter><octave>#{midi / 12 - 1}</octave>"
  end

  def sign_of(sign)
    case sign
    when "|:"
      "<barline location='left'><repeat direction='forward'/></barline>"
    when /\A:\|(\d*)\z/
      "<barline location='right'><repeat direction='backward'#{" times='#{$1}'" unless $1.empty?}/></barline>"
    when /\A\[(.*)\z/
      "<barline location='left'><ending number='#{$1}' type='start'/></barline>"
    when /\A(.*)\]\z/
      "<barline location='right'><ending number='#{$1}' type='stop'/></barline>"
    when "segno", "coda"
      "<direction><direction-type><#{sign}/></direction-type></direction>"
    when /\A</
      sign
    else
      "<direction><direction-type><words>#{sign}</words></direction-type></direction>"
    end
  end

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
