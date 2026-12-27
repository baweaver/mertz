# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Solo
      # A note that sounds from one tick to another.
      class Sounding < T::Struct
        extend T::Sig

        const :start, Integer
        const :stop, Integer
        const :pitch, Integer

        sig { returns(Integer) }
        def length = stop - start

        sig { params(tick: Integer).returns(T::Boolean) }
        def at?(tick) = start <= tick && tick < stop

        sig { params(tick: Integer).returns(Sounding) }
        def until(tick) = Sounding.new(start:, stop: [stop, tick].min, pitch:)

        sig { params(semitones: Integer).returns(Sounding) }
        def up(semitones) = Sounding.new(start:, stop:, pitch: pitch + semitones)

        sig { returns(Span) }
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

        # In ticks: a triplet eighth. Anything as short is part of a figure.
        QUICK = 16

        sig { params(song: Songs::Midi::Song, kind: Symbol).void }
        def initialize(song, kind:)
          @song = song
          @kind = kind
          lines = snapped
          @sung = T.let(FIRST_PART.include?(kind) ? T.must(lines.shift).sort_by(&:start) : [], Line)
          @played = T.let(lines.flatten.sort_by { |note| [note.start, -note.pitch] }, Line)
        end

        sig { returns(Symbol) }
        attr_reader :kind

        # The part that is sung, or nothing.
        sig { returns(Line) }
        attr_reader :sung

        # Every other part.
        sig { returns(Line) }
        attr_reader :played

        # One note at a time.
        sig { returns(Line) }
        def tune
          line = @kind == :slow ? slow_line : [*sung, *(interludes unless @kind == :line)]
          line = line.sort_by(&:start)
          cut = Common::Neighbors.in(line).map { |note, following| note.until(following.start) }
          [*cut, *line.last(1)].select { |note| note.length.positive? }
        end

        private

        # Every track on one grid, so that two rhythms at once stay together.
        sig { returns(T::Array[Line]) }
        def snapped
          all = Songs::Midi.quantise(@song.notes).first.group_by(&:last)
          @song.tracks.reject(&:empty?).map do |track|
            spans = track.map { |start, _, pitch|
              all.fetch(pitch).min_by { |from, _, _| (from - start).abs }
            }
            spans.compact.uniq.map { |start, stop, pitch| Sounding.new(start:, stop:, pitch:) }
          end
        end

        # The top of the accompaniment wherever nobody sings.
        sig { returns(Line) }
        def interludes
          free = played.reject { |note| sung.any? { |other| other.at?(note.start) } }
          line = T.let([], Line)
          free.group_by(&:start).each_value do |struck|
            top = T.must(struck.max_by(&:pitch))
            line << until_voice(top) if tune?(top, after: line.last)
          end

          line
        end

        # Whether a note goes on with the tune, or lies under one that still sounds.
        sig { params(top: Sounding, after: T.nilable(Sounding)).returns(T::Boolean) }
        def tune?(top, after:)
          return false if sung.any? && top.pitch < TUNE_ABOVE

          after.nil? || !after.at?(top.start) || after.pitch < top.pitch
        end

        sig { params(note: Sounding).returns(Sounding) }
        def until_voice(note)
          entry = sung.find { |other| other.start > note.start }
          entry ? note.until(entry.start) : note
        end

        sig { returns(Line) }
        def slow_line
          slow = played.select { |note| note.pitch >= SLOW_ABOVE && !quick?(note) }
          slow.group_by(&:start).values.filter_map { |struck| struck.max_by(&:pitch) }
        end

        # Short, or on the second or third note of a triplet.
        sig { params(note: Sounding).returns(T::Boolean) }
        def quick?(note)
          into = note.start % BEAT
          note.length <= QUICK || (into.positive? && (into % QUICK).zero?)
        end
      end
    end
  end
end
