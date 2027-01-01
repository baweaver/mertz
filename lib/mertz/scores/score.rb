# typed: strict
# frozen_string_literal: true

module Mertz
  module Scores
    # A bar of music. index counts from 0, number is what the score prints. Times and
    # lengths count quarter notes, as Rationals.
    class Bar < T::Struct
      extend T::Sig

      const :index, Integer
      const :number, String
      const :start, Rational
      const :length, Rational
      const :beats, Integer
      const :beat_type, Integer
      const :fifths, Integer

      # How strong a moment is, for a chord finder that listens to strong beats more.
      DOWNBEAT = 1.0
      MIDDLE_OF_BAR = 0.85
      ON_THE_BEAT = 0.7
      OFF_THE_BEAT = 0.5
      QUARTERS_IN_WHOLE = 4
      BEATS_IN_GROUP = 3

      # Eighth notes or shorter can group in threes.
      COMPOUND_BEAT_TYPE = 8

      T::Sig::WithoutRuntime.sig { returns(Rational) }
      def finish = start + length

      T::Sig::WithoutRuntime.sig { returns(Rational) }
      def beat_length
        Rational(compound? ? BEATS_IN_GROUP * QUARTERS_IN_WHOLE : QUARTERS_IN_WHOLE, beat_type)
      end

      # 6/8, 9/8 and so on, felt in groups of three.
      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def compound?
        beat_type >= COMPOUND_BEAT_TYPE && beats > BEATS_IN_GROUP && (beats % BEATS_IN_GROUP).zero?
      end

      T::Sig::WithoutRuntime.sig { params(time: Rational).returns(Float) }
      def accent(time)
        place = time - downbeat
        return DOWNBEAT if place.zero?
        return OFF_THE_BEAT unless (place % beat_length).zero?

        middle = beats.even? && beats > 2 && !compound? && (place % (full_length / 2)).zero?
        middle ? MIDDLE_OF_BAR : ON_THE_BEAT
      end

      # Counted from the barline that a pickup bar leads into.
      T::Sig::WithoutRuntime.sig { returns(Rational) }
      def downbeat = index.zero? && length < full_length ? finish - full_length : start

      private

      T::Sig::WithoutRuntime.sig { returns(Rational) }
      def full_length = Rational(QUARTERS_IN_WHOLE * beats, beat_type)
    end

    # A sounding note. onset and duration count quarter notes, as Rationals.
    class Note < T::Struct
      extend T::Sig

      const :pitch, Theory::Pitch
      const :onset, Rational
      const :duration, Rational
      const :bar, Bar
      const :part, String
      const :staff, String
      const :voice, String

      # Whether it is a hammer-on or a pull-off in guitar music.
      const :slurred, T::Boolean, default: false

      T::Sig::WithoutRuntime.sig { returns(Integer) }
      def midi = pitch.midi

      # The same note, held for longer.
      T::Sig::WithoutRuntime.sig { params(by: Rational).returns(Note) }
      def extended(by:)
        Note.new(pitch:, onset:, duration: duration + by, bar:, part:, staff:, voice:, slurred:)
      end

      T::Sig::WithoutRuntime.sig { returns(Rational) }
      def finish = onset + duration

      T::Sig::WithoutRuntime.sig { params(time: Rational).returns(T::Boolean) }
      def sounding_at?(time) = onset <= time && time < finish

      # How long the note sounds between two moments.
      T::Sig::WithoutRuntime.sig { params(from: Rational, to: Rational).returns(Rational) }
      def overlap(from:, to:) = [[finish, to].min - [onset, from].max, 0r].max
    end

    # The notes and bars of a piece, and questions about what sounds when.
    class Score
      extend T::Sig

      # A syllable that ends a line, with any quotation mark after it.
      PAUSE = /[,.;:!?…]\W*\z/

      T::Sig::WithoutRuntime.sig { returns(REXML::Document) }
      attr_reader :document

      T::Sig::WithoutRuntime.sig { returns(T::Array[Note]) }
      attr_reader :notes

      T::Sig::WithoutRuntime.sig { returns(T::Array[Bar]) }
      attr_reader :bars

      # When each tempo starts, in quarter notes, and its beats per minute.
      T::Sig::WithoutRuntime.sig { returns(T::Array[[Rational, Float]]) }
      attr_reader :tempos

      # When each printed dynamic comes, in quarter notes, and its name.
      T::Sig::WithoutRuntime.sig { returns(T::Array[[Rational, String]]) }
      attr_reader :dynamics

      # When each hairpin starts and stops, in quarter notes, and crescendo or diminuendo.
      T::Sig::WithoutRuntime.sig { returns(T::Array[[Rational, Rational, String]]) }
      attr_reader :hairpins

      # What is printed over the music, and when, in quarter notes.
      T::Sig::WithoutRuntime.sig { returns(T::Array[[Rational, String]]) }
      attr_reader :words

      # The first verse, one syllable at a time, and when each is sung, in quarter notes.
      T::Sig::WithoutRuntime.sig { returns(T::Array[[Rational, String]]) }
      attr_reader :verse

      # Semitones from sounding pitch up to the written page.
      T::Sig::WithoutRuntime.sig { returns(Integer) }
      attr_reader :written_shift

      # Reads MusicXML (.musicxml, .xml or .mxl). guitar: true lowers a plain treble
      # clef by an octave, since guitar music is written an octave above where it sounds. nil lowers what looks like it.
      # The measures come as they are printed. For the order in which they are played, see route and played.
      T::Sig::WithoutRuntime.sig { params(path: String, guitar: T.nilable(T::Boolean), reader: Reader).void }
      def initialize(path, guitar: false, reader: Reader.new(path, guitar:))
        @path = path
        @reader = reader
        @document = T.let(reader.document, REXML::Document)
        @notes = T.let(reader.notes, T::Array[Note])
        @bars = T.let(reader.bars, T::Array[Bar])
        @tempos = T.let(reader.tempos, T::Array[[Rational, Float]])
        @dynamics = T.let(reader.dynamics, T::Array[[Rational, String]])
        @hairpins = T.let(reader.hairpins, T::Array[[Rational, Rational, String]])
        @words = T.let(reader.words, T::Array[[Rational, String]])
        @singer = T.let(reader.singer, T.nilable(String))
        @verse = T.let(reader.verse, T::Array[[Rational, String]])
        @written_shift = T.let(reader.written_shift, Integer)
        @by_bar = T.let(notes_by_bar, T::Array[T::Array[Note]])
      end

      # Whether it looks like guitar music that sounds an octave lower than it says.
      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def guitar_page? = @reader.guitar_page?

      # How its repeats, endings and jumps are played, if it has any.
      T::Sig::WithoutRuntime.sig { returns(T.nilable(Route)) }
      def route
        signs = Signs.new(document, size: bars.size)
        Route.new(signs, bars:) if signs.any?
      end

      # The same score with its measures in the order that they are played, by their indexes. Its document stays
      # as it is printed, so a Writer can't write this one.
      T::Sig::WithoutRuntime.sig { params(order: T::Array[Integer]).returns(Score) }
      def played(order) = Score.new(@path, reader: @reader.in_order(order))

      T::Sig::WithoutRuntime.sig { returns(Rational) }
      def finish = T.must(bars.last).finish

      T::Sig::WithoutRuntime.sig { params(time: Rational).returns(T::Array[Note]) }
      def at(time) = T.must(@by_bar[bar_at(time).index]).select { |note| note.sounding_at?(time) }

      # Every note that sounds between two moments.
      T::Sig::WithoutRuntime.sig { params(from: Rational, to: Rational).returns(T::Array[Note]) }
      def between(from:, to:)
        near = bars.select { |bar| bar.start < to && bar.finish > from }.flat_map { |bar|
          T.must(@by_bar[bar.index])
        }
        near.uniq.select { |note| note.onset < to && note.finish > from }
      end

      # Moments when a note starts.
      T::Sig::WithoutRuntime.sig { params(from: Rational, to: Rational).returns(T::Array[Rational]) }
      def onsets(from: 0r, to: finish)
        between(from:, to:).map(&:onset).select { |time| time >= from && time < to }.uniq.sort
      end

      T::Sig::WithoutRuntime.sig { params(time: Rational).returns(Bar) }
      def bar_at(time)
        following = bars.bsearch_index { |bar| bar.start > time } || bars.size
        T.must(bars[following - 1])
      end

      # True when no two notes ever sound together, as in most solo violin or cello music.
      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def single_line? = onsets.all? { |time| at(time).map(&:midi).uniq.one? }

      # What the voice that has the words sings, one note at a time.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Note]) }
      def sung = notes.select { |note| note.part == @singer }.sort_by(&:onset).uniq(&:onset)

      # Every part that has words.
      T::Sig::WithoutRuntime.sig { returns(T::Set[String]) }
      def singers = @reader.singers

      # Where the words pause: when the syllable after a comma, a full stop and the like is sung.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Rational]) }
      def pauses
        verse.each_cons(2).filter_map { |one, other| T.must(other).first if T.must(one).last.match?(PAUSE) }
      end

      # The highest note struck at each onset that nothing higher sounds over.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Note]) }
      def melody
        onsets.filter_map do |time|
          note = T.must(at(time).max_by(&:midi))
          note if note.onset == time
        end
      end

      # The lowest note struck at each onset that nothing lower sounds under.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Note]) }
      def bass
        onsets.filter_map do |time|
          note = T.must(at(time).min_by(&:midi))
          note if note.onset == time
        end
      end

      private

      # The notes sounding in each bar, including those held over from earlier ones.
      T::Sig::WithoutRuntime.sig { returns(T::Array[T::Array[Note]]) }
      def notes_by_bar
        found = bars.map { T.let([], T::Array[Note]) }
        notes.each do |note|
          bars.drop(note.bar.index).take_while { |bar| bar.start < note.finish }.each { |bar|
            T.must(found[bar.index]) << note
          }
        end

        found
      end
    end
  end
end
