# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Solo
      # What is written high over a tune that somebody gave us, and goes on there: bells, an echo, or a broken chord.
      #
      # It is the top of the music, and so the ear follows it as it does the tune. Under the tune it turns into
      # accompaniment, and in one octave now and in another then it isn't a line at all. So it lies over the tune, with
      # both notes of a pair, and stays in one octave for as long as most of it has room there.
      class Bells
        extend T::Sig

        # So many notes in a measure go on over the tune, if one of them is at least so many semitones over it. Before the
        # tune comes in, high is from C5 up.
        FEWEST = 3
        ABOVE = 3
        HIGH = 72

        # How many octaves up or down they may go.
        OCTAVES = T.let((-3..1).to_a.freeze, T::Array[Integer])

        # Fifteenth fret on the first string, and on the second for the lower note of a pair.
        HIGHEST = T.let(Octaves::HIGH_TOP, Integer)
        LOWER_HIGHEST = T.let(HIGHEST - (Guitar::HIGH_E - Guitar::OPEN_B), Integer)

        # What it costs to change octave, in notes that would have no room: where a measure begins, and elsewhere.
        AT_BARLINE = 3.0
        ANYWHERE = 6.0

        # What an octave costs a note, so that they lie where they were written if they can.
        AWAY = 0.05

        # What a way through the moments costs, and the octave at each of them.
        Path = T.type_alias { [Float, T::Array[Integer]] }

        # Which notes they are.
        T::Sig::WithoutRuntime.sig {
          params(played: Line, tune: Line, measures: T::Array[Songs::Measure]).returns(T::Set[Strike])
        }
        def self.in(played, tune:, measures:)
          over = played.select { |note| note.pitch >= (last_of(tune, tick: note.start)&.pitch || HIGH) }
          inside = over.group_by { |note| Songs::Measure.at(measures, tick: note.start) }.values
          going_on = inside.select { |notes|
            notes.size >= FEWEST &&
              notes.any? { |note| note.pitch >= (last_of(tune, tick: note.start)&.pitch || 0) + ABOVE }
          }
          going_on.flatten.to_set { |note| [note.start, note.pitch] }
        end

        # The last note of a tune that was struck by then.
        T::Sig::WithoutRuntime.sig { params(tune: Line, tick: Integer).returns(T.nilable(Sounding)) }
        def self.last_of(tune, tick:)
          after = tune.bsearch_index { |note| note.start > tick } || tune.size
          tune.fetch(after - 1) if after.positive?
        end

        # notes are where they were written, and tune where it lies now.
        T::Sig::WithoutRuntime.sig {
          params(notes: Line, tune: Line, measures: T::Array[Songs::Measure], reach: Reach).void
        }
        def initialize(notes, tune:, measures:, reach:)
          @reach = reach
          @moments = T.let(notes.group_by(&:start).sort.to_h, T::Hash[Integer, Line])
          @tune = tune
          @firsts = T.let(barlines(measures), T::Set[Integer])
        end

        # Note => how many octaves up. That is nil if it would lie under the tune or past the fifteenth fret, or if no hand
        # can strike it with the tune, since the tune would have to go.
        T::Sig::WithoutRuntime.sig { returns(T::Hash[Strike, T.nilable(Integer)]) }
        def octaves
          cheapest_way.zip(@moments.values).each_with_object({}) do |(octave, notes), found|
            notes.to_a.each { |note| found[[note.start, note.pitch]] = (octave if fits?(note, by: octave)) }
          end
        end

        private

        # The first of them in each measure.
        T::Sig::WithoutRuntime.sig { params(measures: T::Array[Songs::Measure]).returns(T::Set[Integer]) }
        def barlines(measures)
          @moments.keys.group_by { |tick| Songs::Measure.at(measures, tick:) }.values.to_set { |ticks|
            T.must(ticks.first)
          }
        end

        # An octave for every moment.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
        def cheapest_way
          paths = OCTAVES.to_h { |octave| [octave, T.let([0.0, []], Path)] }
          @moments.each_key do |tick|
            paths = OCTAVES.to_h { |octave| [octave, extended(paths, to: octave, tick:)] }
          end

          T.must(paths.values.min_by(&:first)).last
        end

        # The cheapest way to have an octave at a moment.
        T::Sig::WithoutRuntime.sig { params(paths: T::Hash[Integer, Path], to: Integer, tick: Integer).returns(Path) }
        def extended(paths, to:, tick:)
          change = @firsts.include?(tick) ? AT_BARLINE : ANYWHERE
          ways = paths.map { |octave, (cost, way)| [cost + (octave == to ? 0.0 : change), way] }
          cost, way = T.must(ways.min_by(&:first))
          own = @moments.fetch(tick).sum(0.0) { |note| fits?(note, by: to) ? AWAY * to.abs : 1.0 }
          [cost + own, [*way, to]]
        end

        T::Sig::WithoutRuntime.sig { params(note: Sounding, by: Integer).returns(T::Boolean) }
        def fits?(note, by:)
          sung = Bells.last_of(@tune, tick: note.start)
          floor = sung && sung.stop > note.start ? sung.pitch + 1 : Support::BASS_BELOW
          pitch = note.pitch + OCTAVE * by
          return false if sung&.start == note.start && !@reach.both?(T.must(sung).pitch, pitch)

          top = @moments.fetch(note.start).all? { |other| other.pitch <= note.pitch }
          pitch.between?(floor, top ? HIGHEST : LOWER_HIGHEST)
        end
      end
    end
  end
end
