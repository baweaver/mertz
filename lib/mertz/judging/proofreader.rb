# typed: strict
# frozen_string_literal: true

module Mertz
  module Judging
    # A note that may be wrong, and why.
    class Doubt < T::Struct
      extend T::Sig

      # The number of the measure it is in.
      const :measure, Integer
      const :pitch, Integer
      const :kind, Symbol
      const :reason, String

      T::Sig::WithoutRuntime.sig { returns(String) }
      def name = Theory::Semitones.note_name(pitch)
    end

    # Looks for notes in a MIDI file that are likely to be mistakes. It only points them
    # out, since plenty of good music clashes on purpose.
    #
    #   clash      a semitone or minor ninth against a note struck at the same moment
    #   stray      a note the nearby measures don't use, a semitone from one they do
    #   parallel   measures with the same rhythm whose bass or tune differ by semitones
    #   tab        a pitch that disagrees with someone else's tab
    class Proofreader
      extend T::Sig

      # Measures on each side that count as nearby.
      NEARBY = 2

      # A stray's neighbor has to be this common: so many notes, and this share of all.
      FEWEST_NEIGHBORS = 3
      NEIGHBOR_SHARE = 0.08

      # Rhythms with fewer notes than this match by chance.
      FEWEST_IN_RHYTHM = 4

      # Where the bass ends and the tune begins.
      VOICES = T.let(
        {"bass" => 0...Guitar::OPEN_G, "melody" => Guitar::OPEN_G..Theory::Semitones::HIGHEST_PITCH}.freeze,
        T::Hash[String, T::Range[Integer]]
      )

      # The notes of one voice in a measure, as places in @notes.
      class Line < T::Struct
        const :measure, Songs::Measure
        const :notes, T::Array[Integer]
      end

      T::Sig::WithoutRuntime.sig { returns(T::Array[Span]) }
      attr_reader :notes

      # theirs is a tab of the same piece, from Tabs::Reader. pickup is in quarter notes, for a song that
      # doesn't say.
      T::Sig::WithoutRuntime.sig do
        params(
          song: Songs::Midi::Song,
          pickup: Numeric,
          theirs: T.nilable(T::Array[T::Array[Guitar::Place]])
        )
          .void
      end
      def initialize(song, pickup: 0, theirs: nil)
        song = song.with_pickup(pickup) if pickup.positive?
        @notes = T.let(song.quantised.first, T::Array[Span])
        finish = T.must(@notes.map { |_, stop, _| stop }.max)
        @measures = T.let(song.measures(finish:), T::Array[Songs::Measure])
        @members = T.let(members, T::Array[T::Array[Integer]])
        @theirs = theirs
      end

      # In the order the notes are played.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Doubt]) }
      def doubts
        found = clashes + strays + parallels + disagreements
        Common::Sorting.stable_sort_by(found.uniq, &:first).map do |index, kind, reason|
          Doubt.new(measure: measure_of(index).number, pitch: pitch(index), kind:, reason:)
        end
      end

      private

      # A place in @notes, the kind of doubt and the reason for it.
      Finding = T.type_alias { [Integer, Symbol, String] }

      # Which notes start in each measure.
      T::Sig::WithoutRuntime.sig { returns(T::Array[T::Array[Integer]]) }
      def members
        starting = @notes.each_index.group_by { |index| measure_of(index) }
        @measures.map { |measure| starting.fetch(measure, []) }
      end

      T::Sig::WithoutRuntime.sig { params(index: Integer).returns(Songs::Measure) }
      def measure_of(index)
        T.must(@measures.bsearch { |measure| measure.stop > start(index) })
      end

      T::Sig::WithoutRuntime.sig { params(index: Integer).returns(Integer) }
      def start(index) = T.must(@notes[index]).first

      T::Sig::WithoutRuntime.sig { params(index: Integer).returns(Integer) }
      def pitch(index) = T.must(@notes[index]).last

      T::Sig::WithoutRuntime.sig { params(index: Integer).returns(String) }
      def name(index) = Theory::Semitones.note_name(pitch(index))

      T::Sig::WithoutRuntime.sig { returns(T::Array[Finding]) }
      def clashes
        @notes.each_index.group_by { |index| start(index) }.values.flat_map do |together|
          together.product(together).filter_map do |index, other|
            next unless Theory::Semitones.grinds?(pitch(index), pitch(other))

            [index, :clash, "against #{name(other)}"]
          end
        end
      end

      T::Sig::WithoutRuntime.sig { returns(T::Array[Finding]) }
      def strays
        @members.each_with_index.flat_map do |inside, position|
          first = [position - NEARBY, 0].max
          nearby = T.must(@members[first..position + NEARBY]).flatten
          counts = nearby.map { |index| pitch(index) % OCTAVE }.tally
          common = [FEWEST_NEIGHBORS, nearby.size * NEIGHBOR_SHARE].max
          alone = inside.select { |index| stray?(pitch(index), counts:, common:) }
          alone.map { |index| [index, :stray, "only one of its kind nearby"] }
        end
      end

      # counts says how often each pitch class is heard nearby.
      T::Sig::WithoutRuntime.sig do
        params(pitch: Integer, counts: T::Hash[Integer, Integer], common: T.any(Integer, Float))
          .returns(T::Boolean)
      end
      def stray?(pitch, counts:, common:)
        neighbors = [pitch - SEMITONE, pitch + SEMITONE].map { |other|
          counts.fetch(other % OCTAVE, 0)
        }
        counts.fetch(pitch % OCTAVE) == 1 && T.must(neighbors.max) >= common
      end

      T::Sig::WithoutRuntime.sig { returns(T::Array[Finding]) }
      def parallels
        VOICES.flat_map do |voice, range|
          lines_in(range).combination(2).flat_map do |one, other|
            compare(T.must(one), T.must(other), voice:)
          end
        end
      end

      # The top notes of a voice in each measure, for measures with enough of them.
      T::Sig::WithoutRuntime.sig { params(range: T::Range[Integer]).returns(T::Array[Line]) }
      def lines_in(range)
        lines = @measures.zip(@members).map do |measure, inside|
          sung = T.must(inside).select { |index| range.cover?(pitch(index)) }
          tops = sung.group_by { |index| start(index) }.sort.map { |_, together|
            T.must(together.max_by { |index| pitch(index) })
          }
          Line.new(measure:, notes: tops)
        end

        lines.select { |line| line.notes.size >= FEWEST_IN_RHYTHM }
      end

      T::Sig::WithoutRuntime.sig { params(one: Line, other: Line, voice: String).returns(T::Array[Finding]) }
      def compare(one, other, voice:)
        return [] unless rhythm(one) == rhythm(other)

        different = one.notes.zip(other.notes).select { |index, match|
          pitch(index) != pitch(T.must(match))
        }
        close = different.all? { |index, match|
          (pitch(index) - pitch(T.must(match))).abs == SEMITONE
        }
        return [] unless close

        different.flat_map do |index, match|
          match = T.must(match)
          [
            [index, :parallel, "#{voice}: bar #{other.measure.number} has #{name(match)}"],
            [match, :parallel, "#{voice}: bar #{one.measure.number} has #{name(index)}"]
          ]
        end
      end

      # When each note comes, counted from the start of the measure.
      T::Sig::WithoutRuntime.sig { params(line: Line).returns(T::Array[Integer]) }
      def rhythm(line) = line.notes.map { |index| start(index) - line.measure.start }

      # Only where one note stands for one other. Longer differences are usually a repeat
      # or an ending that one version leaves out.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Finding]) }
      def disagreements
        theirs = (@theirs || []).flat_map { |places| places.map(&:first).sort }
        ours = @notes.map(&:last)
        Differences.between(ours, theirs).flat_map do |mine, other|
          next [] unless mine.size == other.size

          mine.zip(other).map do |index, place|
            wanted = Theory::Semitones.note_name(T.must(theirs[T.must(place)]))
            [index, :tab, "the other tab has #{wanted}"]
          end
        end
      end
    end
  end
end
