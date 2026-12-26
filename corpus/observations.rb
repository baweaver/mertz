# typed: strict
# frozen_string_literal: true

require "json"

require_relative "../lib/mertz"

module Corpus
  # Works out the weights in Demand, Character and Musicality again from what was observed, so
  # that anybody can check them. Nothing here is random: the same observations give the same
  # weights. The files in observations/ have only numbers about the music, and none of it.
  module Observations
    extend T::Sig

    FOLDER = T.let(File.expand_path("observations", __dir__), String)

    # How far a weight in the app may be from the one that is worked out, for rounding.
    TOLERANCE = 0.02

    Rows = T.type_alias { T::Array[T::Hash[Symbol, T.untyped]] }

    sig { params(name: String).returns(Rows) }
    def self.read(name)
      JSON.parse(File.read(File.join(FOLDER, "#{name}.json"), encoding: "UTF-8"), symbolize_names: true)
    end

    # What was worked out and what the app has, by name.
    sig { returns(T::Hash[String, [Float, Float]]) }
    def self.weights = {**Levels.weights, **Phrases.weights, **Characters.weights, **Arrangements.weights}

    # The names of those that are too far apart.
    sig { returns(T::Array[String]) }
    def self.outdated
      weights.reject { |_, (found, used)| (found - used).abs <= TOLERANCE * [1.0, used.abs].max }.keys
    end

    sig { params(list: T::Array[Float]).returns(Float) }
    def self.mean(list) = list.sum(0.0) / list.size

    sig { params(list: T::Array[Float]).returns(Float) }
    def self.middle(list) = T.must(list.sort[list.size / 2])

    # How often one of the first is greater than one of the others, where a tie is half.
    sig { params(greater: T::Array[Float], others: T::Array[Float]).returns(Float) }
    def self.told_apart(greater, others)
      wins = greater.sum(0.0) { |one| others.sum(0.0) { |other| one > other ? 1.0 : (one == other ? 0.5 : 0.0) } }
      wins / (greater.size * others.size)
    end

    # How well something finds where songs pause. The first note isn't hard to find, and doesn't count.
    sig do
      params(songs: T::Array[Phrases::Song], blk: T.proc.params(song: Phrases::Song).returns(T::Array[Integer]))
        .returns(Float)
    end
    def self.f1(songs, &blk)
      right = guessed = there = 0
      songs.each do |song|
        first = T.must(song.notes.first).first
        starts, pauses = blk.call(song) - [first], song.pauses - [first]
        right += (starts & pauses).size
        guessed += starts.size
        there += pauses.size
      end

      2.0 * right / [guessed + there, 1].max
    end

    # The levels of the Royal Conservatory's piano syllabus of 2022 by what there is to learn.
    module Levels
      extend T::Sig

      # Keeps the slope from following single pieces.
      CAUTION = 0.5

      sig { returns([Float, Float]) }
      def self.fit
        rows = Observations.read("levels")
        learn = rows.map { |row| Math.log2(row[:learn]) }
        level = rows.map { |row| row[:level].to_f }
        size = rows.size
        both = learn.zip(level).sum(0.0) { |a, b| a * b.to_f }
        squares = learn.sum(0.0) { |a| a * a } + CAUTION
        slope = (both - learn.sum(0.0) * level.sum(0.0) / size) / (squares - learn.sum(0.0) ** 2 / size)
        [((level.sum(0.0) - slope * learn.sum(0.0)) / size).to_f, slope.to_f]
      end

      sig { returns(T::Hash[String, [Float, Float]]) }
      def self.weights
        base, slope = fit
        {
          "level, base" => [base, Mertz::Arranging::Demand::BASE],
          "level, per doubling" => [slope, Mertz::Arranging::Demand::PER_DOUBLING]
        }
      end

      # The share of the pieces whose level is right to one.
      sig { returns(Float) }
      def self.right
        rows = Observations.read("levels")
        base, slope = fit
        rows.count { |row| (base + slope * Math.log2(row[:learn]) - row[:level]).abs <= 1 }.fdiv(rows.size)
      end
    end

    # Where the words of songs pause, by the rhythm of what is sung. Breaths is fitted to every other
    # song, and has to do as well in the rest.
    module Phrases
      extend T::Sig

      Breaths = Mertz::Arranging::Breaths
      Measure = Mertz::Arranging::Measure

      # What each rule may be worth. The gap is 1, and the others are next to it.
      LENGTHS = T.let([1.0, 1.5, 2.0].freeze, T::Array[Float])
      PARALLELS = T.let([0.5, 1.0].freeze, T::Array[Float])
      RESTS = T.let([2.0, 4.0, 6.0].freeze, T::Array[Float])

      class Song < T::Struct
        const :notes, T::Array[Mertz::Arranging::Span]
        const :measures, T::Array[Measure]
        const :pauses, T::Array[Integer]
      end

      sig { returns(T::Array[Song]) }
      def self.songs
        @songs ||= T.let(
          Observations.read("phrases").map { |row| song(row) },
          T.nilable(T::Array[Song])
        )
      end

      sig { params(row: T::Hash[Symbol, T.untyped]).returns(Song) }
      def self.song(row)
        starts = [*row[:measures], row[:notes].last.last]
        measures = starts.each_cons(2).each_with_index.map { |(start, stop), index|
          Measure.new(number: index + 1, start:, stop:, beats: 4, beat_type: 4)
        }
        Song.new(notes: row[:notes].map { |start, stop| [start, stop, 0] }, measures:, pauses: row[:pauses])
      end

      # Every other song, from the first or the second.
      sig { params(from: Integer).returns(T::Array[Song]) }
      def self.half(from) = songs.each_with_index.select { |_, index| index % 2 == from }.map(&:first)

      # The three weights that find the most, and guess the least.
      sig { returns([Float, Float, Float]) }
      def self.fit
        some = half(0)
        T.must(
          LENGTHS.product(PARALLELS, RESTS).max_by { |length, parallel, rest| found(some, length:, parallel:, rest:) }
        )
      end

      # From 0 to 1: the F1 of the places where Breaths starts a phrase.
      sig { params(among: T::Array[Song], length: Float, parallel: Float, rest: Float).returns(Float) }
      def self.found(among, length: Breaths::LENGTH, parallel: Breaths::PARALLEL, rest: Breaths::REST)
        Observations.f1(among) { |song|
          Breaths.new(song.notes, measures: song.measures, length:, parallel:, rest:).starts
        }
      end

      sig { returns(T::Hash[String, [Float, Float]]) }
      def self.weights
        length, parallel, rest = fit
        {
          "phrases, length" => [length, Breaths::LENGTH],
          "phrases, parallel" => [parallel, Breaths::PARALLEL],
          "phrases, rest" => [rest, Breaths::REST]
        }
      end
    end

    # What composers wrote over their music, by what it sounds like.
    module Characters
      extend T::Sig

      # A logistic regression, in so many steps of this size. PULL holds the weights back.
      STEPS = 3000
      RATE = T.let(0.02 / 3, Float)
      PULL = 1.0

      Cue = Mertz::Arranging::Character::Cue
      Cues = T.type_alias { T::Hash[Symbol, Cue] }

      # The words for each side, and the cues that tell them apart.
      SIDES = T.let(
        {
          lively: [%i[calm lively], Mertz::Arranging::Character::LIVELY],
          light: [%i[dark light], Mertz::Arranging::Character::LIGHT]
        }.freeze,
        T::Hash[Symbol, [T::Array[Symbol], Cues]]
      )

      sig { returns(T::Hash[String, [Float, Float]]) }
      def self.weights
        SIDES
          .flat_map { |name, (words, cues)|
            cues.keys.zip(fit(words, cues:)).map { |cue, weight|
              ["#{name}, #{cue}", [weight.to_f, T.must(cues[cue]).weight]]
            }
          }
          .to_h
      end

      # How often it tells a piece of one side from one of the other.
      sig { params(name: Symbol).returns(Float) }
      def self.right(name)
        words, cues = T.must(SIDES[name])
        less, more = sides(words).map { |rows| rows.map { |row| cues.sum(0.0) { |cue, one| one.worth(row[cue]) } } }
        Observations.told_apart(T.must(more), T.must(less))
      end

      # The pieces that have more words of one side than of the other.
      sig { params(words: T::Array[Symbol]).returns([Rows, Rows]) }
      def self.sides(words)
        less, more = T.must(words.first), T.must(words.last)
        rows = Observations.read("characters")
        [rows.select { |row| row[less] > row[more] }, rows.select { |row| row[more] > row[less] }]
      end

      sig { params(words: T::Array[Symbol], cues: Cues).returns(T::Array[Float]) }
      def self.fit(words, cues:)
        less, more = sides(words)
        cases = [*less.map { |row| [row, 0.0] }, *more.map { |row| [row, 1.0] }]
        inputs = cases.map { |row, side| [[1.0, *cues.map { |cue, one| (row[cue] - one.usual) / one.spread }], side] }
        weights = Array.new(cues.size + 1, 0.0)
        STEPS.times { weights = nearer(weights, inputs) }
        weights.drop(1)
      end

      sig { params(weights: T::Array[Float], inputs: T::Array[[T::Array[Float], Float]]).returns(T::Array[Float]) }
      def self.nearer(weights, inputs)
        errors = inputs.map { |values, side|
          side - 1 / (1 + Math.exp(-values.zip(weights).sum(0.0) { |a, b| a * T.must(b) }))
        }
        weights.each_with_index.map do |weight, index|
          slope = inputs.zip(errors).sum(0.0) { |(values, _), error| T.must(values[index]) * T.must(error) }
          weight + RATE * (slope - (index.zero? ? 0.0 : PULL * weight))
        end
      end
    end

    # Written arrangements, heard ones, and written ones that were damaged, by the questions of
    # Musicality.
    module Arrangements
      extend T::Sig

      # A question that tells nothing is still worth this much.
      LEAST = 0.05

      # The share of written arrangements below the start of a scale at most.
      LOWEST = 0.05

      sig { returns(T::Hash[String, [Float, Float]]) }
      def self.weights
        Mertz::Arranging::Musicality
          .scales
          .flat_map { |name, used|
            %w[weight none full].zip(scale(name), used).map { |part, found, one|
              ["#{name}, #{part}", [T.must(found), T.must(one)]]
            }
          }
          .to_h
      end

      sig { params(name: Symbol).returns(T::Array[Float]) }
      def self.scale(name)
        rows = Observations.read("arrangements").group_by { |row| row[:kind] }
        written, heard, damaged = %w[written heard damaged].map { |kind|
          rows.fetch(kind).map { |row| row[name].to_f }
        }
        written, heard, damaged = T.must(written), T.must(heard), T.must(damaged)
        told = (Observations.told_apart(written, heard) + Observations.told_apart(written, damaged)) / 2
        lowest = written.sort[(written.size * LOWEST).floor].to_f
        none = [Observations.middle(heard), Observations.middle(damaged), lowest].min.to_f
        [[(told - 0.5) * 2, LEAST].max, none, Observations.middle(written)]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  Corpus::Observations.weights.each { |name, (found, used)|
    puts(format("%-28s observed %8.3f   used %8.3f", name, found, used))
  }
  puts(format("Levels right to one: %d%%", 100 * Corpus::Observations::Levels.right))
  %i[lively light].each { |name|
    puts(format("%s told right: %d%%", name, 100 * Corpus::Observations::Characters.right(name)))
  }
  puts(
    format(
      "Phrases found in songs it wasn't fitted to: %.2f",
      Corpus::Observations::Phrases.found(Corpus::Observations::Phrases.half(1))
    )
  )
  outdated = Corpus::Observations.outdated
  puts(outdated.empty? ? "Every weight is what was observed." : "Not what was observed: #{outdated.join("; ")}")
  exit(outdated.empty?)
end
