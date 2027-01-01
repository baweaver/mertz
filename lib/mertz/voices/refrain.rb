# typed: strict
# frozen_string_literal: true

module Mertz
  module Voices
    # Finds a tune again after it knows how it goes.
    #
    # Sources
    # - E. Nakamura and K. Yoshii, "Musical Rhythm Transcription Based on Bayesian Piece-Specific Score
    #   Models Capturing Repetitions", 2019. https://arxiv.org/abs/1908.06969
    # - D. Temperley, "Melodic Pattern Repetition and Efficient Encoding: A Corpus Study", 2024.
    #   https://doi.org/10.18061/emr.v18i2.9289
    #
    # Method
    # LeadVoice finds the tune once. Then every measure gets the one of the few rhythms of the piece that suits it,
    # and is compared with the measures whose tune is most like its own, at any height. A note is worth more if it is
    # in that rhythm, and in the shape that the others have, and less if it isn't. With that LeadVoice looks again, three
    # times in all.
    #
    # Why it was chosen
    # A tune that is picked out of a recording takes in some of the accompaniment, and never the same notes twice.
    # Nakamura and Yoshii learn the rhythms of a piece from itself, and Temperley says that a shape comes back in the
    # same place of its measure. In 40 songs whose tune is known it finds more of it than before, 0.616 where it was
    # 0.604, and the rhythm of the tune comes back in 80 measures of 100, as in the real one, where it was 68. It
    # only chooses among the notes that are there, so it can't make anything up.
    class Refrain
      extend T::Sig

      # What it is worth to a note that it starts where the rhythm of its measure has one, and what it
      # costs if it doesn't. Then the same for its place in the shape of measures that are alike.
      RHYTHM = 4.0
      SHAPE = 10.0

      # After so many rounds hardly anything changes.
      ROUNDS = 3

      # What a rhythm costs, what each note does that isn't in it, and what a place without one does.
      NEW = 2.0
      LEFT_OUT = 1.0
      EMPTY = 0.6

      # For each note of a measure that has no rhythm yet, which is more than any would pay.
      WITHOUT = 2.0

      # Measures that are alike share this much, and so many of them have a say.
      ALIKE = 0.5
      MOST = 4

      # A measure with fewer notes has no shape.
      FEWEST = 3

      # A note of the tune, as ticks from its barline and its pitch.
      Mark = T.type_alias { [Integer, Integer] }
      Bar = T.type_alias { T::Array[Mark] }
      Rhythm = T.type_alias { T::Array[Integer] }

      # Another measure: how alike it is, how far up it has to go, and its notes.
      class Partner < T::Struct
        const :alike, Float
        const :up, Integer
        const :bar, T::Array[[Integer, Integer]]
      end

      # The notes come in order of time. bonus is what else is known about each.
      T::Sig::WithoutRuntime.sig {
        params(notes: T::Array[Span], measures: T::Array[Songs::Measure], bonus: T::Array[Float]).void
      }
      def initialize(notes, measures:, bonus:)
        @notes = notes
        @measures = measures
        @bonus = bonus
        @voice = T.let(LeadVoice.new(notes, measures:), LeadVoice)
        @bars = T.let(
          notes.map { |start, _, _| measures.bsearch_index { |measure| measure.stop > start } || measures.size - 1 },
          T::Array[Integer]
        )
      end

      # The notes of the tune, as places in the notes.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
      def places
        ROUNDS.times.reduce(@voice.places(bonus: @bonus)) do |line, _|
          tune = bars_of(line)
          more = worth(tune)
          @voice.places(bonus: @bonus.zip(more).map { |one, other| one + other.to_f })
        end
      end

      private

      T::Sig::WithoutRuntime.sig { params(line: T::Array[Integer]).returns(T::Array[Bar]) }
      def bars_of(line)
        bars = T.let(Array.new(@measures.size) { [] }, T::Array[Bar])
        line.each { |index| T.must(bars[T.must(@bars[index])]) << mark(index) }
        bars
      end

      T::Sig::WithoutRuntime.sig { params(index: Integer).returns(Mark) }
      def mark(index)
        start, _, pitch = T.must(@notes[index])
        [start - T.must(@measures[T.must(@bars[index])]).start, pitch]
      end

      # What each note is worth for the part it has in what comes back.
      T::Sig::WithoutRuntime.sig { params(tune: T::Array[Bar]).returns(T::Array[Float]) }
      def worth(tune)
        rhythms = rhythms_of(tune)
        shapes = shapes_of(tune)
        @notes.each_index.map do |index|
          bar = T.must(@bars[index])
          place = mark(index)
          rhythm = rhythms[bar]
          in_time = rhythm.nil? ? 0.0 : (rhythm.include?(place.first) ? 1.0 : -1.0)
          RHYTHM * in_time + SHAPE * T.must(shapes[bar]).fetch(place, 0.0)
        end
      end

      # The rhythm of each measure, or nil where the tune is silent.
      T::Sig::WithoutRuntime.sig { params(tune: T::Array[Bar]).returns(T::Array[T.nilable(Rhythm)]) }
      def rhythms_of(tune)
        sung = tune.each_index.reject { |index| T.must(tune[index]).empty? }
        found = sung.group_by { |index| length(index) }.values.map { |same|
          same.zip(settled(same.map { |index| T.must(tune[index]).map(&:first) })).to_h
        }
        tune.each_index.map { |index| found.find { |some| some.key?(index) }&.fetch(index) }
      end

      # Each of these rhythms as the nearest of the few that cost the least together.
      T::Sig::WithoutRuntime.sig { params(rhythms: T::Array[Rhythm]).returns(T::Array[Rhythm]) }
      def settled(rhythms)
        prices = rhythms.uniq.to_h { |rhythm| [rhythm, rhythms.map { |one| price(one, rhythm) }] }
        few = Common::ShortestList.of(prices, without: rhythms.map { |one| WITHOUT * one.size }, cost: NEW)
        rhythms.map { |one| T.must(few.min_by { |rhythm| price(one, rhythm) }) }
      end

      T::Sig::WithoutRuntime.sig { params(index: Integer).returns(Integer) }
      def length(index) = T.must(@measures[index]).length

      # What a measure pays to be in a rhythm.
      T::Sig::WithoutRuntime.sig { params(mine: Rhythm, rhythm: Rhythm).returns(Float) }
      def price(mine, rhythm) = LEFT_OUT * (mine - rhythm).size + EMPTY * (rhythm - mine).size

      # For each measure, how sure those that are alike are of a note at each place and pitch.
      T::Sig::WithoutRuntime.sig { params(tune: T::Array[Bar]).returns(T::Array[T::Hash[Mark, Float]]) }
      def shapes_of(tune)
        tune.each_with_index.map { |bar, index| bar.size < FEWEST ? {} : votes(partners(tune, index:)) }
      end

      # The measures that are most like one, and of those the nearest.
      T::Sig::WithoutRuntime.sig { params(tune: T::Array[Bar], index: Integer).returns(T::Array[Partner]) }
      def partners(tune, index:)
        near = tune.each_index.select { |at|
          at != index && length(at) == length(index) && T.must(tune[at]).size >= FEWEST
        }
        found = near.map { |at|
          much, up = alike(T.must(tune[index]), T.must(tune[at]))
          [Partner.new(alike: much, up:, bar: T.must(tune[at])), -(at - index).abs, -at]
        }
        found = found.select { |partner, _, _| partner.alike >= ALIKE }
        found.max_by(MOST) { |partner, away, at| [partner.alike, away, at] }.map(&:first)
      end

      T::Sig::WithoutRuntime.sig { params(partners: T::Array[Partner]).returns(T::Hash[Mark, Float]) }
      def votes(partners)
        said = Hash.new(0.0)
        partners.each { |one| one.bar.each { |place, pitch| said[[place, pitch + one.up]] += one.alike } }
        total = partners.sum(0.0, &:alike)
        said.transform_values { |much| much / total }
      end

      # The share of their notes that two measures have in common, and how far up the other goes for it.
      T::Sig::WithoutRuntime.sig { params(one: Bar, other: Bar).returns([Float, Integer]) }
      def alike(one, other)
        theirs = other.to_h
        moves = one.filter_map { |place, pitch| theirs[place]&.then { |low| pitch - low } }.tally
        up, count = moves.max_by { |by, times| [times, -by.abs, by] }
        [count.to_i.fdiv([one.size, other.size].max), up.to_i]
      end
    end
  end
end
