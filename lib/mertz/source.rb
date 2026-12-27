# typed: strict
# frozen_string_literal: true

module Mertz
  # Music from anywhere: a MIDI file, a score, a recording or a web address.
  class Source < T::Struct
    extend T::Sig

    MIDI = T.let(%w[.mid .midi].freeze, T::Array[String])
    SCORES = T.let(%w[.musicxml .xml .mxl].freeze, T::Array[String])
    COMMON_TIME = T.let([4, 4].freeze, [Integer, Integer])

    const :title, String
    const :song, Arranging::Midi::Song

    # Quarter notes before the first full measure.
    const :pickup, Float, default: 0.0

    # Whether somebody played it, so that every note is in the octave it was meant in.
    const :heard, T::Boolean, default: false

    # Where the tune is, if that is known.
    const :tune, T.nilable(Symbol)

    # What was heard in a recording that was read section by section.
    const :reading, T.nilable(Listening::Sections::Reading)

    # The tempo that was found in a recording, which is a guess.
    const :guessed_bpm, T.nilable(Float)

    # Some of its measures, as a source of its own.
    sig { params(numbers: T::Range[Integer]).returns(Source) }
    def excerpt(numbers)
      finish = song.notes.map { |_, stop, _| stop.ceil }.max || 0
      opening = (pickup * Arranging::BEAT).round
      inside = Arranging::Measure
        .count(song.meters, finish:, pickup: opening)
        .select { |measure| numbers.cover?(measure.number) }
      first, last = inside.first, inside.last
      raise Error, "There are no measures #{numbers.begin}-#{numbers.end}" unless first && last

      changed(song.excerpt(from: first.start, to: last.stop), pickup: first.start.zero? ? pickup : 0.0)
    end

    # At one tempo throughout, in quarter notes a minute.
    sig { params(bpm: Float).returns(Source) }
    def at_tempo(bpm) = changed(song.at_tempo(bpm), pickup:)

    # In another key signature. The notes stay as they are.
    sig { params(key: Key).returns(Source) }
    def in_key(key) = changed(song.in_key(key.signature), pickup:)

    class << self
      extend T::Sig

      # bpm and meter are for recordings, which don't say. With sections they are found for
      # each part of the recording, and beside is another one of the same song.
      sig do
        params(
          name: String,
          bpm: T.nilable(Float),
          meter: [Integer, Integer],
          sections: T::Boolean,
          beside: T.nilable(String),
          freedom: Float,
          piano: T::Boolean
        )
          .returns(Source)
      end
      def open(
        name,
        bpm: nil,
        meter: COMMON_TIME,
        sections: false,
        beside: nil,
        freedom: Arranging::Smoothing::USUAL,
        piano: false
      )
        unless File.file?(name) || name.match?(Listening::Recording::URL)
          raise Error, "#{name} is not a file or a web address"
        end

        case File.extname(name).downcase
        when *MIDI
          song = Arranging::Midi.read(File.binread(name))
          sections ? played_in(name, song:) : new(title: title_of(name), song:)
        when *SCORES
          score = Score.new(name)
          song = Arranging::ScoreSong.from(score)
          new(title: title_of(name), song:, pickup: Arranging::ScoreSong.pickup(score))
        else
          return of_piano(name, freedom:) if piano

          sections ? by_section(name, beside:, freedom:) : recording(name, bpm:, meter:)
        end
      end

      private

      sig { params(name: String).returns(String) }
      def title_of(name) = File.basename(name, ".*")

      sig do
        params(name: String, bpm: T.nilable(Float), meter: [Integer, Integer]).returns(Source)
      end
      def recording(name, bpm:, meter:)
        Listening::Setup.new.prepare(name)
        heard = Listening::Transcription.of(name, bpm:)
        beats, beat_type = meter
        song = heard.song(beats:, beat_type:)
        new(title: heard.title, song:, heard: true, guessed_bpm: (heard.bpm unless bpm))
      end

      # Its notes are what somebody played, so nothing in it needs mending.
      sig { params(name: String, song: Arranging::Midi::Song).returns(Source) }
      def played_in(name, song:)
        reading = Listening::Sections::Performance.read(song)
        new(title: title_of(name), song: reading.song, heard: true, tune: :line)
      end

      sig { params(name: String, beside: T.nilable(String), freedom: Float).returns(Source) }
      def by_section(name, beside:, freedom:)
        Listening::Setup.new.prepare(name)
        recording = Listening::Recording.load(name)
        reading = Listening::Sections::Reading.of(
          recording,
          beside: (Listening::Recording.load(beside) if beside)
        )
        adapted(reading, title: recording.title, freedom:)
      end

      # A recording of a piano and nothing else.
      sig { params(name: String, freedom: Float).returns(Source) }
      def of_piano(name, freedom:)
        Listening::Setup.new.prepare(name)
        Listening::Piano::Files.new.prepare
        recording = Listening::Recording.load(name, rate: Listening::Piano::RATE)
        notes = Listening::Piano.new.call(recording.samples)
        raise Error, "#{name}: no piano heard" if notes.empty?

        adapted(Listening::Sections::Performance.of(notes), title: recording.title, freedom:)
      end

      sig { params(reading: Listening::Sections::Reading, title: String, freedom: Float).returns(Source) }
      def adapted(reading, title:, freedom:)
        song = Listening::Sections::Mender.song_of(reading, title:, freedom:)
        new(title:, song:, heard: true, tune: :line, reading:)
      end
    end

    private

    sig { params(song: Arranging::Midi::Song, pickup: Float).returns(Source) }
    def changed(song, pickup:) = Source.new(title:, song:, pickup:, heard:, tune:, reading:, guessed_bpm:)
  end
end
