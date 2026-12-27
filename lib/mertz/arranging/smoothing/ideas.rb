# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    class Smoothing
      # Makes a tune out of a few ideas.
      #
      # Sources
      # - E. Nakamura and K. Yoshii, "Musical Rhythm Transcription Based on Bayesian Piece-Specific Score
      #   Models Capturing Repetitions", 2019. https://arxiv.org/abs/1908.06969
      # - D. Temperley, "Melodic Pattern Repetition and Efficient Encoding: A Corpus Study", 2024.
      #   https://doi.org/10.18061/emr.v18i2.9289
      #
      # Method
      # An idea is the tune of one measure, at any height. Each measure pays for how badly an idea fits what was
      # heard in it: little for a note that something else played there, more for one that only rings, and the
      # most for one that nobody heard, or for one of its own that is left out. Every idea costs something as
      # well, and the ideas that cost the least together are the tune. See ShortestList. A measure that no idea
      # fits keeps its notes, and so does a place where nobody heard what the idea has there.
      #
      # Why it was chosen
      # A recording is heard anew each time, so its tune never says the same thing twice, and that is what tells
      # it from written music. Nakamura and Yoshii let the piece teach the model which rhythms it has, and
      # that wrote down more of them right. Temperley says that what comes back is a shape in its place of the
      # measure. This is both at once, for an adaptation, which may leave the recording where it is unclear.
      class Ideas
        extend T::Sig

        # What an idea costs with full freedom.
        NEW = 7.0

        # What a note of an idea costs where another voice had it, where it only rang, and where it wasn't.
        BORROWED = 0.25
        RINGING = 0.6
        MADE_UP = 1.0

        # What it costs to leave out a note, and one that lasts a beat.
        LEFT_OUT = 0.6
        LONG = 1.0

        # What it costs that a long note of an idea starts between the beats.
        OFF_BEAT = 0.5

        # More than any idea would cost, for each note and by itself.
        WITHOUT = 1.2

        # In ticks: the longest gap in the tune that is closed with full freedom.
        CLOSED = T.let(4 * BEAT, Integer)

        # A measure with fewer notes has no idea.
        FEWEST = 2

        # Ticks from the barline, the length and the pitch.
        Note = T.type_alias { [Integer, Integer, Integer] }
        Idea = T.type_alias { T::Array[Note] }

        # What was heard in a measure.
        class Heard < T::Struct
          const :length, Integer
          const :beats, T::Array[Integer]
          const :tune, T::Array[[Integer, Integer, Integer]]
          const :struck, T::Set[[Integer, Integer]]
          const :sounds, Spans
        end

        sig { params(tune: Spans, others: Spans, measures: T::Array[Measure], freedom: Float).void }
        def initialize(tune, others:, measures:, freedom:)
          @measures = measures
          @freedom = freedom
          @heard = T.let(
            measures.map { |measure| heard(measure, tune:, others:) },
            T::Array[Heard]
          )
        end

        # The tune, made of its ideas.
        sig { returns(Spans) }
        def call
          sung = @heard.each_index.select { |index| @heard.fetch(index).tune.size >= FEWEST }
          chosen = sung
            .group_by { |index| @heard.fetch(index).length }
            .values
            .map { |same| settled(same) }
            .reduce({}, :merge)
          line = @measures.each_with_index.flat_map { |measure, index|
            chosen.fetch(index, @heard.fetch(index).tune).map { |start, length, pitch|
              [start + measure.start, start + length + measure.start, pitch]
            }
          }
          singing(line)
        end

        private

        # Each note goes on to the next, where it isn't too far.
        sig { params(line: Spans).returns(Spans) }
        def singing(line)
          line.zip(line.drop(1)).map do |(start, stop, pitch), following|
            coming = following&.first
            [start, coming && coming - stop <= CLOSED * @freedom ? coming : stop, pitch]
          end
        end

        sig { params(measure: Measure, tune: Spans, others: Spans).returns(Heard) }
        def heard(measure, tune:, others:)
          inside, under = [tune, others].map { |line|
            line.select { |start, stop, _| start < measure.stop && stop > measure.start }.map { |start, stop, pitch|
              [start - measure.start, stop - measure.start, pitch]
            }
          }
          Heard.new(
            length: measure.length,
            beats: measure.beat_places,
            tune: T.must(inside).reject { |start, _, _| start.negative? }.map { |start, stop, pitch|
              [start, stop - start, pitch]
            },
            struck: T.must(under).to_set { |start, _, pitch| [start, pitch % OCTAVE] },
            sounds: T.must(inside) + T.must(under)
          )
        end

        # For measures as long as each other: the idea of each, where it belongs.
        sig { params(same: T::Array[Integer]).returns(T::Hash[Integer, Idea]) }
        def settled(same)
          ideas = same.map { |index| @heard.fetch(index).tune }.uniq { |notes| shape(notes) }
          fitted = ideas.to_h { |idea| [idea, same.map { |index| fitted(idea, @heard.fetch(index)) }] }
          prices = fitted.transform_values { |list| list.map(&:last) }
          book = ShortestList.of(
            prices,
            without: same.map { |index| WITHOUT * @heard.fetch(index).tune.size },
            cost: NEW * @freedom
          )
          same.each_with_index.to_h { |index, at|
            best = T.must(book.min_by { |idea| T.must(prices.fetch(idea)[at]) })
            [index, as_heard(T.must(fitted.fetch(best)[at]).first, @heard.fetch(index))]
          }
        end

        # Where nobody heard the note of the idea, but another one of the tune, that one stays, and so does its
        # octave. A phrase that comes back often ends in another way.
        sig { params(notes: Idea, heard: Heard).returns(Idea) }
        def as_heard(notes, heard)
          own = heard.tune.to_h { |start, _, pitch| [start, pitch] }
          notes.map do |start, length, pitch|
            other = own.fetch(start, pitch)
            same = ((other - pitch) % OCTAVE).zero?
            [start, length, same || missing(start, pitch, heard:) >= MADE_UP ? other : pitch]
          end
        end

        sig { params(notes: Idea).returns(T::Array[[Integer, Integer]]) }
        def shape(notes) = notes.map { |start, _, pitch| [start, pitch - T.must(notes.first).last] }

        # An idea at the height where it fits a measure best, and what that costs.
        sig { params(idea: Idea, heard: Heard).returns([Idea, Float]) }
        def fitted(idea, heard)
          own = heard.tune.to_h { |start, _, pitch| [start, pitch] }
          moves = idea.filter_map { |start, _, pitch| own[start]&.-(pitch) }.uniq
          moves = [T.must(heard.tune.first).last - T.must(idea.first).last] if moves.empty?
          found = moves
            .map { |up| idea.map { |start, length, pitch| [start, length, pitch + up] } }
            .map { |notes| [notes, price(notes, heard:, own:)] }
          T.must(found.min_by(&:last))
        end

        sig { params(notes: Idea, heard: Heard, own: T::Hash[Integer, Integer]).returns(Float) }
        def price(notes, heard:, own:)
          made = notes.sum(0.0) { |start, _, pitch| own[start] == pitch ? 0.0 : missing(start, pitch, heard:) }
          places = notes.to_set { |start, _, pitch| [start, pitch] }
          off = notes.count { |start, length, _| length >= BEAT && !heard.beats.include?(start) }
          made +
            OFF_BEAT *
            off +
            heard.tune.sum(0.0) { |start, length, pitch|
              places.include?([start, pitch]) ? 0.0 : (length >= BEAT ? LONG : LEFT_OUT)
            }
        end

        sig { params(start: Integer, pitch: Integer, heard: Heard).returns(Float) }
        def missing(start, pitch, heard:)
          return BORROWED if heard.struck.include?([start, pitch % OCTAVE])

          rings = heard.sounds.any? { |from, to, other|
            from <= start && to > start && ((other - pitch) % OCTAVE).zero?
          }
          rings ? RINGING : MADE_UP
        end
      end
    end
  end
end
