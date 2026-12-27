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
    def self.weights = {
      **Levels.weights,
      **Phrases.weights,
      **Tunes.weights,
      **Meters.weights,
      **Characters.weights,
      **Arrangements.weights
    }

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
          "level, base" => [base, Mertz::Grading::Demand::BASE],
          "level, per doubling" => [slope, Mertz::Grading::Demand::PER_DOUBLING]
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

      Breaths = Mertz::Voices::Breaths
      Measure = Mertz::Songs::Measure

      # What each rule may be worth. The gap is 1, and the others are next to it.
      LENGTHS = T.let([1.0, 1.5, 2.0].freeze, T::Array[Float])
      PARALLELS = T.let([0.5, 1.0].freeze, T::Array[Float])
      RESTS = T.let([2.0, 4.0, 6.0].freeze, T::Array[Float])

      class Song < T::Struct
        const :notes, T::Array[Mertz::Span]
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

    # How hard guitar pieces of each grade are for the hands, by Mertz's own measure.
    module Grades
      extend T::Sig

      # The share of the pieces of a grade that a ceiling lets through, and for music with more voices.
      MOST = 0.75
      VOICES_MOST = 0.9

      Point = T.type_alias { [Float, Float] }

      sig { returns(T::Array[Point]) }
      def self.points = Observations.read("grades").map { |row| [row[:grade].to_f, row[:strain].to_f] }

      # The line that has so many of them under it and lies nearest to them all. It goes through two
      # of them, so every pair is tried.
      # https://doi.org/10.2307/1913643
      sig { params(most: Float).returns(Point) }
      def self.fit(most)
        points = self.points.sort
        lines = points.combination(2).filter_map { |one, other|
          line_through(T.must(one), T.must(other)) if T.must(one).first < T.must(other).first
        }
        T.must(lines.uniq.min_by { |base, slope| miss(points, line: [base, slope], most:) })
      end

      sig { params(one: Point, other: Point).returns(Point) }
      def self.line_through(one, other)
        slope = (other.last - one.last) / (other.first - one.first)
        [one.last - slope * one.first, slope]
      end

      sig { params(points: T::Array[Point], line: Point, most: Float).returns(Float) }
      def self.miss(points, line:, most:)
        base, slope = line
        points.sum(0.0) { |grade, strain|
          off = strain - base - slope * grade
          off.positive? ? most * off : (most - 1) * off
        }
      end

      sig { returns(T::Hash[String, [Float, Float]]) }
      def self.weights
        base, slope = fit(MOST)
        voices_base, voices_slope = fit(VOICES_MOST)
        {
          "ceiling, base" => [base, Mertz::Grading::Demand::STRAIN_BASE],
          "ceiling, per grade" => [slope, Mertz::Grading::Demand::STRAIN_PER_GRADE],
          "ceiling with voices, base" => [voices_base, Mertz::Grading::Demand::VOICES_BASE],
          "ceiling with voices, per grade" => [voices_slope, Mertz::Grading::Demand::VOICES_PER_GRADE]
        }
      end
    end

    # Songs as a heap of notes, and which of them somebody sings. LeadVoice is fitted to every other
    # song, as it is written and as a recording would have it, and has to find the tunes of the rest.
    module Tunes
      extend T::Sig

      LeadVoice = Mertz::Voices::LeadVoice

      # A structured perceptron: where the line that it finds isn't the one that is sung, the
      # weights move from the first to the second. The average of all of them is what counts.
      # https://aclanthology.org/W02-1001/
      ROUNDS = 15

      # Only how the weights compare says something, so the largest of them is this.
      LARGEST = 3.0

      # What a recording does to a song: how many notes it loses and makes up, the semitones that
      # those are away, and the doublings by which a length may be wrong. SHORTEST is in ticks.
      LOST = 0.1
      MADE_UP = 0.1
      AWAY = T.let([12, -12, 7, 19].freeze, T::Array[Integer])
      OFF = 1.0
      SHORTEST = 6
      SEED = 4

      # A note, and whether somebody sings it.
      class Row < T::Struct
        const :start, Integer
        const :stop, Integer
        const :pitch, Integer
        const :sung, T::Boolean
      end

      class Song < T::Struct
        const :notes, T::Array[Mertz::Span]
        const :sung, T::Array[Integer]
        const :voice, LeadVoice

        extend T::Sig

        sig { params(rows: T::Array[Row], measures: T::Array[Mertz::Songs::Measure]).returns(Song) }
        def self.of(rows, measures:)
          notes = rows.map { |row| [row.start, row.stop, row.pitch] }
          new(
            notes:,
            sung: rows.each_index.select { |index| T.must(rows[index]).sung },
            voice: LeadVoice.new(notes, measures:)
          )
        end
      end

      sig { returns(T::Array[T::Array[Row]]) }
      def self.rows
        @rows ||= T.let(
          Observations.read("tunes").map { |song|
            song[:notes].map { |note|
              start, length, pitch, sung = note
              Row.new(start:, stop: start + length, pitch:, sung: sung == 1)
            }
          },
          T.nilable(T::Array[T::Array[Row]])
        )
      end

      # The measures of each song. They are written down by where they start and their meter.
      sig { returns(T::Array[T::Array[Mertz::Songs::Measure]]) }
      def self.measures
        @measures ||= T.let(
          Observations.read("tunes").map { |song|
            starts = [*song[:measures].drop(1).map(&:first), song[:notes].last.first + 1]
            song[:measures].zip(starts).map.with_index(1) { |((start, beats, beat_type), stop), number|
              Mertz::Songs::Measure.new(number:, start:, stop:, beats:, beat_type:)
            }
          },
          T.nilable(T::Array[T::Array[Mertz::Songs::Measure]])
        )
      end

      # Every other song, from the first or the second.
      sig { params(from: Integer, heard: T::Boolean).returns(T::Array[Song]) }
      def self.half(from, heard: false)
        random = Random.new(SEED)
        some = rows.zip(measures).each_with_index.select { |_, index| index % 2 == from }.map(&:first)
        some.map { |one, bars| Song.of(heard ? as_heard(one, random:) : one, measures: T.must(bars)) }
      end

      sig { params(rows: T::Array[Row], random: Random).returns(T::Array[Row]) }
      def self.as_heard(rows, random:)
        left = rows.reject { random.rand < LOST }.map { |row|
          length = [((row.stop - row.start) * 2.0 ** random.rand(-OFF..OFF)).round, SHORTEST].max
          Row.new(start: row.start, stop: row.start + length, pitch: row.pitch, sung: row.sung)
        }
        made_up = left.select { random.rand < MADE_UP }.map { |row|
          Row.new(start: row.start, stop: row.stop, pitch: row.pitch + AWAY.fetch(random.rand(AWAY.size)), sung: false)
        }
        [*left, *made_up].uniq { |row| [row.start, row.pitch] }.sort_by { |row| [row.start, row.pitch] }
      end

      sig { returns(T::Array[Float]) }
      def self.fit
        songs = half(0).zip(half(0, heard: true)).flatten.compact
        weights = LeadVoice::WEIGHTS.map { 0.0 }
        total = weights
        ROUNDS.times do
          songs.each do |song|
            weights = nearer(weights, song:)
            total = total.zip(weights).map { |one, other| one + T.must(other) }
          end
        end

        largest = T.must(total.map(&:abs).max)
        total.map { |one| LARGEST * one / largest }
      end

      sig { params(weights: T::Array[Float], song: Song).returns(T::Array[Float]) }
      def self.nearer(weights, song:)
        right, found = [song.sung, song.voice.line(weights)].map { |line| song.voice.sum_of(line) }
        weights.zip(T.must(right), T.must(found)).map { |one, more, less|
          one + (T.must(more) - T.must(less)) / song.sung.size
        }
      end

      # From 0 to 1: the F1 of the notes that are found, over all songs together.
      sig do
        params(among: T::Array[Song], blk: T.proc.params(song: Song).returns(T::Array[Integer])).returns(Float)
      end
      def self.found(among, &blk)
        lines = among.map { |song| [blk.call(song), song.sung] }
        2.0 * lines.sum { |line, sung| (line & sung).size } / lines.sum { |line, sung| line.size + sung.size }
      end

      # What LeadVoice has to beat: the highest note, unless a higher one still sounds.
      sig { params(song: Song).returns(T::Array[Integer]) }
      def self.highest(song)
        song.notes.each_index.select do |index|
          start, _, pitch = T.must(song.notes[index])
          song.notes.none? { |from, to, other| from <= start && to > start && other > pitch }
        end
      end

      sig { returns(T::Hash[String, [Float, Float]]) }
      def self.weights
        LeadVoice::WEIGHTS.zip(fit).to_h { |(name, used), found| ["tune, #{name}", [T.must(found), used]] }
      end
    end

    # Written pieces with one meter, played as a recognizer would hear them, and what MeterJudge
    # answers about them in each meter that they could be.
    module Meters
      extend T::Sig

      Judge = Mertz::Listening::Timing::MeterJudge

      # A regression that chooses between the candidates, in so many steps of this size. PULL holds the
      # weights back.
      STEPS = 150
      RATE = 0.4
      PULL = 0.02

      # Every so many pieces are kept out in turn, to test on.
      FOLDS = 4

      class Piece < T::Struct
        const :meter, String
        const :answers, T::Array[T::Array[Float]]
      end

      sig { returns(T::Array[Piece]) }
      def self.pieces
        @pieces ||= T.let(
          Observations.read("meters").map { |row| Piece.new(meter: row[:meter], answers: row[:answers]) },
          T.nilable(T::Array[Piece])
        )
      end

      # The names of the candidates. A beat of 4/4 that has three parts is as good as one that has two.
      sig { params(meter: String).returns(T::Array[Integer]) }
      def self.right_for(meter)
        names = meter == "4/4" ? %w[4/4 12/8] : [meter]
        Judge::CANDIDATES.each_index.select { |index| names.include?(Judge::CANDIDATES.fetch(index).to_s) }
      end

      sig { params(among: T::Array[Piece]).returns(T::Array[Float]) }
      def self.fit(among = pieces)
        weights = Array.new(T.must(T.must(among.first).answers.first).size, 0.0)
        STEPS.times do
          slopes = among.map { |piece| slope_of(piece, weights:) }.transpose.map { |list| list.sum(0.0) / among.size }
          weights = weights.zip(slopes).map { |weight, slope| weight + RATE * (slope.to_f - PULL * weight) }
        end

        weights
      end

      # Where the weights would have to go to make the right meters likelier.
      sig { params(piece: Piece, weights: T::Array[Float]).returns(T::Array[Float]) }
      def self.slope_of(piece, weights:)
        shares = likely(piece.answers, weights:)
        right = right_for(piece.meter)
        sure = right.sum(0.0) { |index| shares.fetch(index) }
        pulls = shares.each_with_index.map { |share, index| (right.include?(index) ? share / sure : 0.0) - share }
        piece
          .answers
          .zip(pulls)
          .map { |list, pull| list.map { |answer| answer * pull.to_f } }
          .transpose
          .map { |list|
            list.sum(0.0)
          }
      end

      # How likely each candidate is.
      sig { params(answers: T::Array[T::Array[Float]], weights: T::Array[Float]).returns(T::Array[Float]) }
      def self.likely(answers, weights:)
        worth = answers.map { |list| Judge.worth(list, weights:) }
        best = worth.max.to_f
        shares = worth.map { |one| Math.exp(one - best) }
        shares.map { |share| share / shares.sum(0.0) }
      end

      # The share of the pieces whose meter is right, when the weights come from the others.
      sig { returns(Float) }
      def self.right
        found = FOLDS.times.sum { |fold|
          kept, others = pieces.each_with_index.partition { |_, index| index % FOLDS == fold }.map { |list|
            list.map(&:first)
          }
          weights = fit(T.must(others))
          T.must(kept).count { |piece| right?(piece, weights:) }
        }
        found.fdiv(pieces.size)
      end

      sig { params(piece: Piece, weights: T::Array[Float]).returns(T::Boolean) }
      def self.right?(piece, weights:)
        shares = likely(piece.answers, weights:)
        names = Judge::CANDIDATES.map(&:to_s)
        best = names.uniq.max_by { |name| shares.zip(names).sum(0.0) { |share, one| one == name ? share : 0.0 } }
        right_for(piece.meter).any? { |index| names[index] == best }
      end

      sig { returns(T::Hash[String, [Float, Float]]) }
      def self.weights
        fit.zip(Judge::WEIGHTS).each_with_index.to_h { |(found, used), index|
          ["meter, answer #{index + 1}", [found, used.to_f]]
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

      Cue = Mertz::Songs::Character::Cue
      Cues = T.type_alias { T::Hash[Symbol, Cue] }

      # The words for each side, and the cues that tell them apart.
      SIDES = T.let(
        {
          lively: [%i[calm lively], Mertz::Songs::Character::LIVELY],
          light: [%i[dark light], Mertz::Songs::Character::LIGHT]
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

    # Written arrangements, the same ones with mistakes in them, and those with one figure under all of it, by the questions of Musicality.
    module Arrangements
      extend T::Sig

      # A question that tells nothing is still worth this much.
      LEAST = 0.05

      # The share of written arrangements below the start of a scale at most.
      LOWEST = 0.05

      sig { returns(T::Hash[String, [Float, Float]]) }
      def self.weights
        Mertz::Judging::Musicality
          .scales
          .flat_map { |name, used|
            %w[weight none full].zip(scale(name), used).map { |part, found, one|
              ["#{name}, #{part}", [T.must(found), T.must(one)]]
            }
          }
          .to_h
      end

      # How the wrong ones went wrong: by mistakes, or by one figure under all of it. The second is for the questions
      # about life, which music with mistakes in it answers as well as before.
      sig { params(name: Symbol).returns(String) }
      def self.wrong(name) = Mertz::Judging::Musicality::PARTS.fetch(:life).include?(name) ? "flat" : "damaged"

      sig { params(name: Symbol).returns(T::Array[Float]) }
      def self.scale(name)
        rows = Observations.read("arrangements").group_by { |row| row[:kind] }
        written, *others = ["written", wrong(name)].map { |kind|
          rows.fetch(kind).filter_map { |row| row[name]&.to_f }
        }
        written = T.must(written)
        told = others.sum(0.0) { |list| Observations.told_apart(written, list) } / others.size
        lowest = written.sort[(written.size * LOWEST).floor].to_f
        none = [*others.map { |list| Observations.middle(list) }, lowest].min.to_f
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
  tunes = Corpus::Observations::Tunes
  {"as written" => false, "as heard" => true}.each { |name, heard|
    songs = tunes.half(1, heard:)
    puts(
      format(
        "Tunes found %s: %.2f, and %.2f by the highest note",
        name,
        tunes.found(songs) { |song| song.voice.places },
        tunes.found(songs) { |song| tunes.highest(song) }
      )
    )
  }
  puts(format("Meters right in pieces it wasn't fitted to: %d%%", 100 * Corpus::Observations::Meters.right))
  outdated = Corpus::Observations.outdated
  puts(outdated.empty? ? "Every weight is what was observed." : "Not what was observed: #{outdated.join("; ")}")
  exit(outdated.empty?)
end
