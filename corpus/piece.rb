# typed: strict
# frozen_string_literal: true

require "json"

require_relative "../lib/mertz"

# Public domain music to test Mertz on. sources.json says where each file is from.
module Corpus
  FOLDER = T.let(__dir__.to_s, String)

  # Where rake corpus:export writes. Git ignores it.
  EXPORTS = T.let(File.expand_path("../tmp/exports", __dir__), String)

  class Piece < T::Struct
    extend T::Sig

    const :file, String
    const :title, String
    const :composer, String

    # What it was written for: guitar, song or piano.
    const :kind, String

    # Semitones to move it by, to suit the guitar.
    const :transpose, Integer

    # Its length in quarter notes, which MIDI doesn't record.
    const :pickup, Numeric
    const :license, String
    const :page, String
    const :source, String
    const :sha256, String
    const :score, T.nilable(String)
    const :score_sha256, T.nilable(String)

    sig { returns(String) }
    def name = File.basename(file, ".mid")

    sig { returns(String) }
    def full_title = "#{composer}: #{title}"

    sig { returns(String) }
    def midi = File.binread(File.join(FOLDER, file))

    sig { returns(Mertz::Tabs::Tab) }
    def tab
      song = Mertz::Songs::Midi.read(midi).with_pickup(pickup)
      Mertz::Arranging::Converter.call(song, title: full_title, transpose:)
    end

    # What makes the tabs that a player gets, from nothing but the file. It remembers them.
    sig { returns(Mertz::Maker) }
    def maker = @maker ||= T.let(Mertz::Maker.new(Mertz::Source.open(File.join(FOLDER, file))), T.nilable(Mertz::Maker))

    # As a solo that carries the tune, for one of SOLOS.
    sig { returns(Mertz::Tabs::Tab) }
    def solo
      tune = SOLOS.fetch(name)
      Mertz::Maker.new(Mertz::Source.open(File.join(FOLDER, file)), tune:, transpose:).tab
    end
  end

  PIECES = T.let(
    JSON
      .parse(File.read(File.join(FOLDER, "sources.json")), symbolize_names: true)
      .map { |entry| Piece.new(**entry) }
      .freeze,
    T::Array[Piece]
  )

  # What is measured as a solo too, with where its tune is: a song with its voice in a part of its own, and piano music that
  # keeps the left hand on the move.
  SOLOS = T.let(
    {"schumann-ich-grolle-nicht" => :voice, "scriabin-etude-op2-no1" => :found}.freeze,
    T::Hash[String, Symbol]
  )
end
