# typed: strict
# frozen_string_literal: true

require "json"

require_relative "../mertz"

module Mertz
  # The mertz command. Each command returns an Answer, to print as text or JSON.
  class CLI
    extend T::Sig

    USAGE = <<~TEXT
      Guitar tab from any music.

      mertz SONG            writes SONG-guitar.pdf

      SONG is a MIDI file, a MusicXML score, a recording, a video or a web address.
      For other formats, name the file: -o song.txt, .musicxml, .mid, .mp3 or .wav

      mertz help            everything else it can do
    TEXT

    MORE = <<~TEXT
      Checking:
        mertz check SONG.mid [--against TAB.txt]  notes that are likely to be wrong
        mertz audit TAB.musicxml                  measures that are hard to play
        mertz compare A.json B.json -o OUT.svg    tabs of the same music, as a picture

      Harmony, for scores in MusicXML (.musicxml, .xml or .mxl):
        mertz chords SCORE                        the chord under each bar
        mertz keys SCORE                          keys and tunings that suit a piece
        mertz fill SCORE -o OUT                   inner notes between a melody and a bass
        mertz bass SCORE -o OUT                   the bass that a solo line implies
        mertz parallels SCORE                     parallel fifths and octaves

      Chords, as symbols (G7/B) or shapes, sixth string first (x20003):
        mertz voicings CHORD                      playable shapes
        mertz blend FROM TO                       ways to get from one chord to another
        mertz harmonize "C D E F" --key C         a chord for each note of a bass line
        mertz thin "G2 D3 G3 B3 D4 G4"            what to drop from a chord that is too big
        mertz scale A harmonic_minor              a scale and the chords on it
    TEXT

    # What a command found, for a person and for a program.
    class Answer < T::Struct
      const :lines, T::Array[String]
      const :data, T.untyped
    end

    class Options < T::Struct
      prop :key, T.nilable(String)
      prop :tuning, T.nilable(String)
      prop :guitar, T::Boolean, default: false
      prop :stretch, Float, default: 1.0
      prop :melody, T.nilable(String)
      prop :bass, T.nilable(String)
      prop :voices, T.nilable(Integer)
      prop :strategies, T.nilable(T::Array[Symbol])
      prop :style, T.nilable(Symbol)
      prop :rhythm, Symbol, default: :block
      prop :chords, T.nilable(String)
      prop :transpose, T.nilable(T.any(Integer, String))
      prop :capo, Integer, default: 0
      prop :pickup, T.nilable(Float)
      prop :bpm, T.nilable(Float)
      prop :difficulty, T.nilable(Integer)
      prop :highlights, T.nilable(T::Array[T::Range[Integer]])
      prop :tune, T.nilable(Symbol)
      prop :tremolo, T.nilable(String)
      prop :harmonics, T::Boolean, default: false
      prop :levels, T::Boolean, default: false
      prop :segments, T::Boolean, default: false
      prop :practice, T::Boolean, default: false
      prop :insights, T::Boolean, default: false
      prop :odd, T::Boolean, default: false
      prop :sections, T::Boolean, default: false
      prop :beside, T.nilable(String)
      prop :piano, T::Boolean, default: false
      prop :freedom, Float, default: Arranging::Smoothing::USUAL
      prop :duet, T::Boolean, default: false
      prop :measures, T.nilable(T::Range[Integer])
      prop :meter, [Integer, Integer], default: [4, 4]
      prop :against, T.nilable(String)
      prop :plan, T.nilable(String)
      prop :limit, T.nilable(Integer)
      prop :files, T::Array[String], default: []
      prop :json, T::Boolean, default: false
    end
  end
end

require_relative "cli/option_reader"
require_relative "cli/command"
require_relative "cli/analysis"
require_relative "cli/writing"
require_relative "cli/checking"
require_relative "cli/make"

module Mertz
  class CLI
    GROUPS = T.let([Analysis, Writing, Checking].freeze, T::Array[T.class_of(Command)])

    # Runs a command line and returns the exit status.
    sig { params(words: T::Array[String]).returns(Integer) }
    def self.run(words)
      new.run(words.map { |word| word.dup.force_encoding(Encoding::UTF_8) })
    rescue Error, OptionParser::ParseError => e
      warn(e.message)
      1
    end

    sig { params(words: T::Array[String]).returns(Integer) }
    def run(words)
      options = Options.new
      parser = OptionReader.new(options).parser
      command, *arguments = parser.parse(words)
      if command.nil? || command == "help"
        puts(command ? parser : USAGE)
        return 0
      end

      answer = answer_to(command, options:, arguments:)
      puts(options.json ? JSON.pretty_generate(answer.data) : answer.lines)
      0
    end

    private

    sig do
      params(command: String, options: Options, arguments: T::Array[String]).returns(Answer)
    end
    def answer_to(command, options:, arguments:)
      GROUPS.each do |group|
        answer = group.new(options, arguments).answer(command)
        return answer if answer
      end

      Make.new(options, arguments).answer(command)
    end
  end
end
