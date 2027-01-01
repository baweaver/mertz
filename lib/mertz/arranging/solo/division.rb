# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Solo
      # A note that sounds from one tick to another.
      class Sounding
        extend T::Sig

        T::Sig::WithoutRuntime.sig { returns(Integer) }
        attr_reader :start

        T::Sig::WithoutRuntime.sig { returns(Integer) }
        attr_reader :stop

        T::Sig::WithoutRuntime.sig { returns(Integer) }
        attr_reader :pitch

        T::Sig::WithoutRuntime.sig { params(start: Integer, stop: Integer, pitch: Integer).void }
        def initialize(start:, stop:, pitch:)
          @start = start
          @stop = stop
          @pitch = pitch
        end

        T::Sig::WithoutRuntime.sig { returns(Integer) }
        def length = stop - start

        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(T::Boolean) }
        def at?(tick) = start <= tick && tick < stop

        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(Sounding) }
        def until(tick) = Sounding.new(start:, stop: [stop, tick].min, pitch:)

        T::Sig::WithoutRuntime.sig { params(semitones: Integer).returns(Sounding) }
        def up(semitones) = Sounding.new(start:, stop:, pitch: pitch + semitones)

        T::Sig::WithoutRuntime.sig { returns(Span) }
        def span = [start, stop, pitch]
      end

      Line = T.type_alias { T::Array[Sounding] }

      # Tells the tune from what accompanies it.
      class Division
        extend T::Sig

        # voice is the first part, with the top of the others where it rests. top is the
        # highest note at each moment, and slow the highest that isn't part of quick figures.
        # line is a first part that nobody sings, so it can lie as high as a guitar sings best, and
        # nothing else is the tune where it rests.
        KINDS = T.let(%i[voice line top slow].freeze, T::Array[Symbol])
        FIRST_PART = T.let(%i[voice line].freeze, T::Array[Symbol])

        # A tune in an interlude doesn't go below this, or it is accompaniment.
        TUNE_ABOVE = 64

        # The same for a slow tune over quick figures, which may lie lower.
        SLOW_ABOVE = 57

        # In ticks: a voice that rests no longer is only breathing. The tunes of 17 songs had 108 notes of the piano
        # there, among them those that reviewers took for mistakes in three of the songs.
        BREATH = BEAT

        # So many different notes in a measure under a held one are a line. Fewer are a chord that repeats.
        LINE = 3

        # In ticks: a triplet eighth. Anything as short is part of a figure.
        QUICK = 16

        T::Sig::WithoutRuntime.sig { params(song: Songs::Midi::Song, kind: Symbol).void }
        def initialize(song, kind:)
          @song = song
          @kind = kind
          @measures = T.let(song.measures, T::Array[Songs::Measure])
          lines = snapped
          @sung = T.let(FIRST_PART.include?(kind) ? tops(T.must(lines.shift)) : [], Line)
          @parts = T.let(lines, T::Array[Line])
          @played = T.let(lines.flatten.sort_by { |note| [note.start, -note.pitch] }, Line)
        end

        T::Sig::WithoutRuntime.sig { returns(Symbol) }
        attr_reader :kind

        # The part that is sung, or nothing.
        T::Sig::WithoutRuntime.sig { returns(Line) }
        attr_reader :sung

        # Every other part.
        T::Sig::WithoutRuntime.sig { returns(Line) }
        attr_reader :played

        # One note at a time.
        T::Sig::WithoutRuntime.sig { returns(Line) }
        def tune
          line = @kind == :slow ? slow_line : [*sung, *(interludes unless @kind == :line)]
          line = line.sort_by(&:start)
          cut = Common::Neighbors.in(line).map { |note, following| note.until(following.start) }
          [*cut, *line.last(1)].select { |note| note.length.positive? }
        end

        # What goes on above the tune, and stays there.
        T::Sig::WithoutRuntime.sig { returns(T::Set[Strike]) }
        def over
          line = tune
          @song.over |
            still.select { |tick, pitch|
              after = line.bsearch_index { |note| note.start > tick } || line.size
              after.positive? && pitch > line.fetch(after - 1).pitch
            }
        end

        # Where nobody has to look for the tune, what goes on high above it.
        T::Sig::WithoutRuntime.sig { returns(T::Set[Strike]) }
        def bells
          @bells ||= T.let(
            @kind == :line ? Bells.in(@played, tune:, measures: @measures) : Set.new,
            T.nilable(T::Set[Strike])
          )
        end

        # What the other hands play where one hand has the tune under a top that only repeats, and nobody sings.
        T::Sig::WithoutRuntime.sig { returns(T::Set[Strike]) }
        def still
          @still ||= T.let(
            (passages&.others || []).reject { |tick, _| sung_at?(tick) }.to_set,
            T.nilable(T::Set[Strike])
          )
        end

        private

        # Where a hand has the tune. A singer's pianist may have it in the left one between the verses, as in Schubert's
        # Erlkönig, whose right hand strikes one chord for measures.
        T::Sig::WithoutRuntime.sig { returns(T.nilable(Voices::StillTop)) }
        def passages
          return unless %i[top voice].include?(@kind)

          @passages ||= T.let(
            Voices::StillTop.new(@parts.map { |part| part.map(&:span) }, measures: @measures),
            T.nilable(Voices::StillTop)
          )
        end

        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(T::Boolean) }
        def sung_at?(tick) = singing.any? { |note| note.at?(tick) }

        # One note at a time. Where a score prints two for a singer to choose from, the higher one is the tune, and the other
        # is for who doesn't reach it.
        T::Sig::WithoutRuntime.sig { params(part: Line).returns(Line) }
        def tops(part) = part.group_by(&:start).sort.map { |_, struck| T.must(struck.max_by(&:pitch)) }

        # Every track that has notes.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Line]) }
        def snapped
          @song.snapped.reject(&:empty?).map do |track|
            track.map { |start, stop, pitch| Sounding.new(start:, stop:, pitch:) }
          end
        end

        # The top of the accompaniment wherever nobody sings.
        T::Sig::WithoutRuntime.sig { returns(Line) }
        def interludes
          free = played.reject { |note|
            still.include?([note.start, note.pitch]) || sung_at?(note.start)
          }
          tops = free.group_by(&:start).values.map { |struck| T.must(struck.max_by(&:pitch)) }
          line = T.let([], Line)
          tops.each { |top| line << until_voice(top) if tune?(top, after: line.last) }
          @kind == :top ? [*line, *going_on(tops - line, line:)] : line
        end

        # The part that is sung, with each note until the next one if the singer only takes a breath between them. What
        # an accompaniment strikes meanwhile isn't an interlude.
        T::Sig::WithoutRuntime.sig { returns(Line) }
        def singing
          @singing ||= T.let(
            [
              *Common::Neighbors.in(sung).map { |note, following|
                breath = following.start - note.stop
                breath.between?(1, BREATH) ? Sounding.new(start: note.start, stop: following.start, pitch: note.pitch) : note
              },
              *sung.last(1)
            ],
            T.nilable(Line)
          )
        end

        # Where the tune goes on under its own last note, which is held for longer than a measure in the same hand.
        # An inner note or two there are a chord.
        T::Sig::WithoutRuntime.sig { params(under: Line, line: Line).returns(Line) }
        def going_on(under, line:)
          measures = under.group_by { |note| Songs::Measure.at(@measures, tick: note.start).start }
          measures.flat_map do |start, notes|
            length = Songs::Measure.at(@measures, tick: start).length
            held = line.reverse_each.find { |note| note.start <= start && note.length > length }
            goes_on = held ? notes.select { |note| held.at?(note.start) && note.start > held.start } & hand_of(held) : []
            goes_on.uniq(&:pitch).size >= LINE ? goes_on : []
          end
        end

        # The part that has a note.
        T::Sig::WithoutRuntime.sig { params(note: Sounding).returns(Line) }
        def hand_of(note) = @parts.find { |part| part.include?(note) } || []

        # Whether a note goes on with the tune, or lies under one that still sounds.
        T::Sig::WithoutRuntime.sig { params(top: Sounding, after: T.nilable(Sounding)).returns(T::Boolean) }
        def tune?(top, after:)
          return false if sung.any? && top.pitch < TUNE_ABOVE && !hand_sings?(top.start)

          after.nil? || !after.at?(top.start) || after.pitch < top.pitch
        end

        # Whether one hand has the tune then, which may lie low.
        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(T::Boolean) }
        def hand_sings?(tick)
          @hands ||= T.let(passages&.call&.map(&:first) || [], T.nilable(T::Array[T::Range[Integer]]))
          @hands.any? { |time| time.cover?(tick) }
        end

        T::Sig::WithoutRuntime.sig { params(note: Sounding).returns(Sounding) }
        def until_voice(note)
          entry = sung.find { |other| other.start > note.start }
          entry ? note.until(entry.start) : note
        end

        T::Sig::WithoutRuntime.sig { returns(Line) }
        def slow_line
          slow = played.select { |note| note.pitch >= SLOW_ABOVE && !quick?(note) }
          slow.group_by(&:start).values.filter_map { |struck| struck.max_by(&:pitch) }
        end

        # Short, or on the second or third note of a triplet.
        T::Sig::WithoutRuntime.sig { params(note: Sounding).returns(T::Boolean) }
        def quick?(note)
          # A dotted beat isn't in triplets, so its quarter notes count.
          into = Songs::Measure.at(@measures, tick: note.start).into_beat(note.start) % BEAT
          note.length <= QUICK || (into.positive? && (into % QUICK).zero?)
        end
      end
    end
  end
end
