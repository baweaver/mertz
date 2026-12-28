# typed: false
# frozen_string_literal: true

# Short ways to write down tab and MIDI for the arranging specs.
module TabHelpers
  STANDARD = Mertz::Guitar::Fretboard::TUNINGS["standard"]
  BAR = Mertz::BAR
  BEAT = Mertz::BEAT

  # A minute of silence at sixty beats a minute, in 4/4 and G major.
  def blank_song = Mertz::Songs::Midi::Song.new(
    tracks: [],
    tempos: [[0.0, 60.0]],
    meters: [[0, 4, 4]],
    keys: [[0.0, 1]]
  )

  # "x 3 2 0 1 0", low E first -> [[pitch, string, fret], ...]
  def places(tab)
    tab.split.each_with_index.filter_map { |fret, string|
      [STANDARD[string] + fret.to_i, string, fret.to_i] if fret != "x"
    }
  end

  # pickup is in quarter notes.
  def tab_of(notes, title: "study", tuning: "standard", pickup: 0, **options)
    song = Mertz::Songs::Midi.read(midi_of(notes)).with_pickup(pickup)
    Mertz::Arranging::Converter.call(song, title: title, tuning: tuning, **options)
  end

  def midi_of(notes) = Mertz::Songs::Midi.write(notes, like: blank_song)

  # The measures in a tab's MusicXML, as [number, whether it is a pickup].
  def printed_measures(tab)
    document = REXML::Document.new(tab.musicxml)
    document.get_elements("//measure").map do |measure|
      [measure.attributes["number"].to_i, measure.attributes["implicit"] == "yes"]
    end
  end

  # Reads a tab's MusicXML back with Score, which shares no code with the writer.
  def read_back(tab)
    in_folder do |folder|
      path = File.join(folder, "tab.musicxml")
      File.write(path, tab.musicxml)
      Mertz::Scores::Score.new(path)
    end
  end

  # A MIDI file with one track for each part, after one for the meter. Notes are
  # [start, stop, pitch]. A meter's second number is a power of two.
  def midi_file(*parts, meter: [4, 2])
    sequence = MIDI::Sequence.new
    sequence.ppqn = BEAT
    opening = MIDI::Track.new(sequence)
    opening.events << MIDI::TimeSig.new(*meter, 24, 8)
    sequence.tracks << opening
    parts.each { |notes| sequence.tracks << track_of(notes, sequence:) }
    file = StringIO.new("".b)
    sequence.write(file)
    file.string
  end

  # Eight measures: two of introduction, then a tune over i, iv and V in A minor.
  def song(**options)
    roots = [45, 50, 45, 50, 52, 45, 52, 45]
    chords = {45 => [57, 60, 64], 50 => [57, 62, 65], 52 => [56, 59, 64]}
    tunes = {45 => [69, 72, 71, 69], 50 => [74, 72, 71, 69], 52 => [71, 74, 71, 68]}
    beat = -> (bar, number, pitch) {
      [
        bar * BAR + number * BEAT,
        bar * BAR + (number + 1) * BEAT,
        pitch
      ]
    }
    voice = (2...8).flat_map { |bar|
      tunes[roots[bar]].each_with_index.map { |pitch, number| beat.(bar, number, pitch) }
    }
    right = roots.each_with_index.flat_map { |root, bar|
      4.times.flat_map { |number| chords[root].map { |pitch| beat.(bar, number, pitch) } }
    }
    left = roots.each_with_index.map { |root, bar| [bar * BAR, (bar + 1) * BAR, root] }
    midi_file(voice, right, left, **options)
  end

  private

  def track_of(notes, sequence:)
    events = notes.flat_map do |start, stop, pitch|
      [[stop, 0, MIDI::NoteOff.new(0, pitch, 0)], [start, 1, MIDI::NoteOn.new(0, pitch, 80)]]
    end

    track = MIDI::Track.new(sequence)
    track.events = events.sort_by { |tick, order, _| [tick, order] }.map do |tick, _, event|
      event.time_from_start = tick
      event
    end
    track.recalc_delta_from_times
    track
  end
end
