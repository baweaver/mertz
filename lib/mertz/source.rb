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

    # The tempo that was found in a recording, which is a guess.
    const :guessed_bpm, T.nilable(Float)

    class << self
      extend T::Sig

      # bpm and meter are for recordings, which don't say.
      sig do
        params(name: String, bpm: T.nilable(Float), meter: [Integer, Integer]).returns(Source)
      end
      def open(name, bpm: nil, meter: COMMON_TIME)
        unless File.file?(name) || name.match?(Listening::Recording::URL)
          raise Error, "#{name} is not a file or a web address"
        end

        case File.extname(name).downcase
        when *MIDI
          new(title: title_of(name), song: Arranging::Midi.read(File.binread(name)))
        when *SCORES
          score = Score.new(name)
          song = Arranging::ScoreSong.from(score)
          new(title: title_of(name), song:, pickup: Arranging::ScoreSong.pickup(score))
        else
          recording(name, bpm:, meter:)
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
    end
  end
end
