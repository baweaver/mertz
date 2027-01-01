# typed: strict
# frozen_string_literal: true

module Mertz
  # Music from anywhere: a MIDI file, a score, a recording or a web address.
  class Source < T::Struct
    extend T::Sig

    MIDI = T.let(%w[.mid .midi].freeze, T::Array[String])
    SCORES = T.let(%w[.musicxml .xml .mxl].freeze, T::Array[String])

    # Printed music.
    PRINT = T.let([Scanning::Page::PDF, *Scanning::Page::PICTURES].freeze, T::Array[String])

    # Quarter notes a minute that make sense.
    TEMPOS = T.let((10.0..600.0), T::Range[Float])

    # Files that people try, and that have no notes in them that Mertz can read.
    OTHERS = T.let(
      %w[.txt .md .doc .docx .json .yml .svg .heic .gp .gp3 .gp4 .gp5 .gpx .mscz .sib .musx].freeze,
      T::Array[String]
    )

    # Bytes that are enough to tell whether a file is something to read, and what is in none of those.
    LOOKED_AT = 1024
    NOT_TEXT = T.let(/[\x00-\x08\x0E-\x1F]/, Regexp)

    COMMON_TIME = T.let([4, 4].freeze, [Integer, Integer])

    # What to say about how a recording was heard.
    PIANO_MODEL = "The model for pianos hears this recording well, so the notes are from that. For the other one, " \
      "add --no-piano."
    NO_PIANO_MODEL = T.let(
      "A piano or a guitar would be heard better with a model that mertz setup downloads " \
        "(#{Listening::Piano::Files::SIZE}).",
      String
    )
    CHANGING = "It changes its speed, so each part has a tempo and a meter of its own. For one tempo, add --bpm."

    # What to say about music that was read from a page.
    READ = "Read from print, where a computer makes mistakes, so check it against the page. "

    KEEP = "To correct it, add --score read.musicxml, change that file in a notation program, and make the tab from it."
    KEPT = "To correct it, change %s in a notation program, and make the tab from that."

    # What its files are called.
    const :title, String

    # What a score says it is called, and who wrote it.
    const :credits, Scores::Credits, factory: -> { Scores::Credits.new }
    const :song, Songs::Midi::Song

    # Whether somebody played it, so that every note is in the octave it was meant in.
    const :heard, T::Boolean, default: false

    # Where the tune is, if that is known.
    const :tune, T.nilable(Symbol)

    # What was heard in a recording that was read section by section.
    const :reading, T.nilable(Listening::Sections::Reading)

    # The tempo that was found in a recording, which is a guess.
    const :guessed_bpm, T.nilable(Float)

    # What was found out about a recording, and how to overrule it.
    const :findings, T::Array[String], default: []

    # The pickup that was found in a MIDI file, in quarter notes, since those don't say.
    const :found_pickup, T.nilable(Float)

    # Whether it is a score for guitar that doesn't say it sounds an octave lower.
    const :guitar_page, T::Boolean, default: false

    # The score that it comes from, if that has repeats or jumps, and what was done about them.
    const :score, T.nilable(Scores::Score)
    const :repeats, T.nilable(String)

    # What to print over it. A file name without a space has hyphens in their place.
    T::Sig::WithoutRuntime.sig { returns(String) }
    def heading = credits.title || (title.include?(" ") ? title : title.tr("-_", " "))

    T::Sig::WithoutRuntime.sig { returns(T.nilable(String)) }
    def composer = credits.composer

    # The music that this is a part of. A part may be as hard as it is in the whole.
    const :whole, T.nilable(Songs::Midi::Song)

    # Quarter notes before the first full measure.
    T::Sig::WithoutRuntime.sig { returns(Float) }
    def pickup = song.pickup.fdiv(BEAT)

    # The measures with these numbers on the page of the score. Without repeats those are the numbers of the tab.
    # What comes again in the same way is there once. Ask before anything else about the source is changed.
    T::Sig::WithoutRuntime.sig { params(numbers: T::Range[Integer]).returns(Source) }
    def passage(numbers)
      score = self.score() or return excerpt(numbers)
      route = T.must(score.route)
      order = route.passage(numbers)
      raise Error, "There are no measures #{numbers.begin}-#{numbers.end}" if order.empty?

      Source.written_out(score, title:, order:, note: route.left_out(numbers, order:), whole: whole || song)
    end

    # Some of its measures, as a source of its own.
    T::Sig::WithoutRuntime.sig { params(numbers: T::Range[Integer]).returns(Source) }
    def excerpt(numbers)
      inside = song.measures.select { |measure| numbers.cover?(measure.number) }
      first, last = inside.first, inside.last
      raise Error, "There are no measures #{numbers.begin}-#{numbers.end}" unless first && last

      changed(song.excerpt(from: first.start, to: last.stop), whole: whole || song)
    end

    # At one tempo throughout, in quarter notes a minute.
    T::Sig::WithoutRuntime.sig { params(bpm: Float).returns(Source) }
    def at_tempo(bpm) = changed(song.at_tempo(bpm))

    # With a pickup of so many quarter notes, for a file that doesn't say.
    T::Sig::WithoutRuntime.sig { params(beats: Float).returns(Source) }
    def with_pickup(beats) = changed(song.with_pickup(beats), found_pickup: nil)

    # In another key signature. The notes stay as they are.
    T::Sig::WithoutRuntime.sig { params(key: Theory::Key).returns(Source) }
    def in_key(key) = changed(song.in_key(key.signature))

    class << self
      extend T::Sig

      # bpm and meter are for recordings, which don't say. With sections they are found for each part of the recording,
      # so they can't be given, and beside is another one of the same song. piano says whether a recording is a piano and
      # nothing else. If it is nil, the model for pianos is tried if it is there, and never downloaded. The first
      # recording needs a gem that Mertz doesn't depend on. With install it is installed, and without it is asked for.
      # Printed music needs it too. pages are those to read of a PDF, and keep is where to write the score.
      T::Sig::WithoutRuntime.sig do
        params(
          name: String,
          bpm: T.nilable(Float),
          meter: T.nilable([Integer, Integer]),
          sections: T::Boolean,
          beside: T.nilable(String),
          piano: T.nilable(T::Boolean),
          install: T::Boolean,
          pages: T.nilable(T::Range[Integer]),
          keep: T.nilable(String)
        )
          .returns(Source)
      end
      def open(
        name,
        bpm: nil,
        meter: nil,
        sections: false,
        beside: nil,
        piano: nil,
        install: false,
        pages: nil,
        keep: nil
      )
        [name, beside].compact.each { |one| check_name(one) }
        check_tempo(bpm)

        kind = kind_of(name)
        return from_score(name) if kind == :score
        return from_print(name, pages:, keep:, install:) if kind == :print

        check_free(bpm:, meter:) if sections || piano
        return from_midi(name, sections:) if kind == :midi

        prepare([name, beside].compact, piano: piano == true, install:)
        return of_piano(name, beside:) if piano

        sections ? by_section(name, beside:) : recording(name, bpm:, meter:, piano: piano.nil?)
      end

      # Whether it is :midi, a :score, :print or a :recording. Raises if it is none of them.
      T::Sig::WithoutRuntime.sig { params(name: String).returns(Symbol) }
      def kind_of(name)
        return :recording if name.match?(Listening::Recording::URL)
        raise Error, "#{name} is not a file or a web address" unless File.file?(name)

        ending = File.extname(name).downcase
        return :score if SCORES.include?(ending)
        return :print if PRINT.include?(ending)
        # A MIDI file may have another name, and says itself what it is.
        return :midi if MIDI.include?(ending) || File.binread(name, Songs::Midi::HEADER.size) == Songs::Midi::HEADER
        return :recording unless OTHERS.include?(ending) || text?(name)

        raise(
          Error,
          "#{name} isn't music that Mertz can read. It takes MIDI files (.mid), MusicXML scores " \
            "(#{SCORES.join(", ")}), printed music (.pdf, .png, .jpg), recordings and videos. Notation programs can save " \
            "the first two."
        )
      end

      # A score with its measures in the order that they are played.
      # note is something more to say about it, and whole the music that it is a part of.
      T::Sig::WithoutRuntime.sig do
        params(
          score: Scores::Score,
          title: String,
          order: T::Array[Integer],
          note: T.nilable(String),
          whole: T.nilable(Songs::Midi::Song),
          findings: T::Array[String]
        )
          .returns(Source)
      end
      def written_out(score, title:, order:, note: nil, whole: nil, findings: [])
        song = Songs::FromScore.from(score, order:)
        first, last = [song.measures.first, song.measures.last].map { |measure| T.must(measure).number }
        repeats = T.must(score.route).describe(order, count: T.must(first)..T.must(last))
        credits = Scores::Credits.of(score.document)
        guitar_page = score.guitar_page?
        new(
          title:,
          credits:,
          song:,
          guitar_page:,
          score:,
          repeats: [repeats, note].compact.join(" "),
          whole:,
          findings:
        )
      end

      private

      # Whether it is something to read, whatever its name says. No recording begins with nothing but letters.
      T::Sig::WithoutRuntime.sig { params(name: String).returns(T::Boolean) }
      def text?(name)
        start = File.binread(name, LOOKED_AT).to_s.dup.force_encoding(Encoding::UTF_8).scrub("")
        !start.empty? && !start.match?(NOT_TEXT)
      end

      # A piano needs no other model by itself, but two recordings are compared by it.
      T::Sig::WithoutRuntime.sig { params(names: T::Array[String], piano: T::Boolean, install: T::Boolean).void }
      def prepare(names, piano:, install:)
        names.each { |one| Listening::Setup.new(install:).prepare(one, piano: piano && names.one?) }
      end

      T::Sig::WithoutRuntime.sig { params(name: String).void }
      def check_name(name)
        return if File.file?(name)
        raise Error, "#{name} is not a file or a web address" unless name.match?(Listening::Recording::URL)
        return unless [*MIDI, *SCORES].include?(File.extname(name).downcase)

        raise Error, "Mertz gets only recordings from the web. Download #{name} and give it the file."
      end

      T::Sig::WithoutRuntime.sig { params(bpm: T.nilable(Float)).void }
      def check_tempo(bpm)
        return if bpm.nil? || TEMPOS.cover?(bpm)

        raise Error, "--bpm goes from #{TEMPOS.begin.to_i} to #{TEMPOS.end.to_i}"
      end

      # What is read section by section has a tempo and a meter for each.
      T::Sig::WithoutRuntime.sig { params(bpm: T.nilable(Float), meter: T.nilable([Integer, Integer])).void }
      def check_free(bpm:, meter:)
        return unless bpm || meter

        raise Error, "--sections and --piano find the tempo and the meter themselves. Leave out --bpm and --meter."
      end

      T::Sig::WithoutRuntime.sig { params(name: String, sections: T::Boolean).returns(Source) }
      def from_midi(name, sections:)
        song = Songs::Midi.read(File.binread(name))
        return played_in(name, song:) if sections

        found_pickup = Songs::Upbeat.in(song)
        new(title: title_of(name), song: found_pickup ? song.with_pickup(found_pickup) : song, found_pickup:)
      end

      # Printed music, which is made into a score first.
      T::Sig::WithoutRuntime.sig do
        params(name: String, pages: T.nilable(T::Range[Integer]), keep: T.nilable(String), install: T::Boolean)
          .returns(Source)
      end
      def from_print(name, pages:, keep:, install:)
        Scanning::Files.new.prepare(install:)
        written = Scanning::Scanner.new.call(name, pages:)
        Dir.mktmpdir("mertz") do |folder|
          path = keep || File.join(folder, "#{title_of(name)}.musicxml")
          File.write(path, written)
          from_score(path, title: title_of(name), findings: [READ + (keep ? format(KEPT, keep) : KEEP)])
        end
      end

      # A score, which says everything itself.
      T::Sig::WithoutRuntime.sig { params(name: String, title: String, findings: T::Array[String]).returns(Source) }
      def from_score(name, title: title_of(name), findings: [])
        score = Scores::Score.new(name)
        route = score.route
        return written_out(score, title:, order: route.order, findings:) if route

        new(
          title:,
          credits: Scores::Credits.of(score.document),
          song: Songs::FromScore.from(score),
          guitar_page: score.guitar_page?,
          findings:
        )
      end

      T::Sig::WithoutRuntime.sig { params(name: String).returns(String) }
      def title_of(name) = File.basename(name, ".*")

      # piano says whether to try that model.
      T::Sig::WithoutRuntime.sig do
        params(name: String, bpm: T.nilable(Float), meter: T.nilable([Integer, Integer]), piano: T::Boolean)
          .returns(Source)
      end
      def recording(name, bpm:, meter:, piano:)
        here = Listening::Piano::Files.new.here?
        heard = Listening::Listener.new(piano: (Listening::Piano.new if piano && here)).call(name, bpm:)
        parts = heard.by_section unless bpm || meter
        beats, beat_type = meter || COMMON_TIME
        new(
          title: heard.title,
          song: parts || heard.song(beats:, beat_type:),
          heard: true,
          guessed_bpm: (heard.bpm unless bpm || parts),
          findings: findings(heard, parts:, missing: piano && !here)
        )
      end

      # missing says that the model for pianos would have been tried.
      T::Sig::WithoutRuntime.sig do
        params(heard: Listening::Transcription, parts: T.nilable(Songs::Midi::Song), missing: T::Boolean)
          .returns(T::Array[String])
      end
      def findings(heard, parts:, missing:)
        [
          (PIANO_MODEL if heard.surer),
          (NO_PIANO_MODEL if missing),
          (CHANGING if parts)
        ].compact
      end

      # Its notes are what somebody played, so nothing in it needs mending.
      T::Sig::WithoutRuntime.sig { params(name: String, song: Songs::Midi::Song).returns(Source) }
      def played_in(name, song:)
        reading = Listening::Sections::Performance.read(song)
        new(title: title_of(name), song: reading.song, heard: true, tune: :line)
      end

      T::Sig::WithoutRuntime.sig { params(name: String, beside: T.nilable(String)).returns(Source) }
      def by_section(name, beside:)
        recording = Listening::Recording.load(name)
        reading = Listening::Sections::Reading.of(
          recording,
          beside: (Listening::Recording.load(beside) if beside)
        )
        adapted(reading, title: recording.title)
      end

      # A recording of a piano and nothing else. Another arrangement of the song says what is missing, and which of the
      # notes are the tune.
      T::Sig::WithoutRuntime.sig { params(name: String, beside: T.nilable(String)).returns(Source) }
      def of_piano(name, beside:)
        Listening::Piano::Files.new.prepare
        recording = Listening::Recording.load(name, rate: Listening::Piano::RATE)
        notes = Listening::Piano.new.call(recording.samples)
        raise Error, "#{name}: no piano heard" if notes.empty?

        loudness = Listening::Sections::Loudness.of(recording)
        other = ear_of(Listening::Recording.load(beside)) if beside
        if other
          half = recording.halved
          notes += Listening::Piano::Missed.new(ear_of(half), recording: half, beside: other).among(notes)
        end

        reading = Listening::Sections::Performance.of(notes, loudness:, beside: other)
        adapted(reading, title: recording.title)
      end

      T::Sig::WithoutRuntime.sig { params(recording: Listening::Recording).returns(Listening::Sections::Ear) }
      def ear_of(recording) = Listening::Sections::Ear.new(Listening::Recognizer.new.frames(recording))

      T::Sig::WithoutRuntime.sig { params(reading: Listening::Sections::Reading, title: String).returns(Source) }
      def adapted(reading, title:)
        raise Error, "#{title}: no notes heard" if reading.song.notes.empty?

        song = Listening::Checking::Mender.song_of(reading, title:)
        new(title:, song:, heard: true, tune: :line, reading:)
      end
    end

    private

    T::Sig::WithoutRuntime.sig {
      params(song: Songs::Midi::Song, whole: T.nilable(Songs::Midi::Song), found_pickup: T.nilable(Float)).returns(
        Source
      )
    }
    def changed(song, whole: self.whole(), found_pickup: self.found_pickup())
      Source.new(
        title:,
        credits:,
        song:,
        heard:,
        tune:,
        reading:,
        guessed_bpm:,
        findings:,
        found_pickup:,
        guitar_page:,
        repeats:,
        whole:
      )
    end
  end
end
