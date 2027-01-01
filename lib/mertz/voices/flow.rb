# typed: strict
# frozen_string_literal: true

module Mertz
  module Voices
    # Whether every voice sings on, or stutters in and out.
    #
    # Sources
    # - D. Huron, "Tone and Voice", 2001, from which the idea is that a voice is heard as one when its notes
    #   follow each other without a gap and near in pitch. https://doi.org/10.1525/mp.2001.19.1.1
    # - The voices are those of InnerLines, with the tune over them and the bass under them.
    #
    # Method
    # On the piano each note of a voice leads to the next. A tab that has one of the two should have both, in
    # no further apart than they were, and the first should sound until the second comes, if it did before. The
    # answer is the share of these steps that a tab carries over, of all that it has a part in. So to leave a voice
    # out for a whole phrase costs two steps at most, and to drop every other note of it costs them all.
    class Flow
      extend T::Sig

      # A voice, and what became of each of its steps.
      Steps = T.type_alias { T::Array[Symbol] }

      # In ticks: a voice that rests for longer starts anew.
      REST = 96

      # In ticks: how early a note may stop and still lead on.
      LOOSE = 12

      # In semitones: a voice goes no further from note to note without being heard as two.
      NEAR = 7

      # Strikes of a note to look back at for one that still rings.
      AROUND = 6

      # Inner voices to follow.
      INNER = 2

      T::Sig::WithoutRuntime.sig { params(song: Songs::Midi::Song, tab: Tabs::Tab).void }
      def initialize(song, tab)
        @song = song
        @tab = tab
      end

      # The share of the steps that sing on, from 0 to 1.
      T::Sig::WithoutRuntime.sig { returns(Float) }
      def score = share(steps.values.flatten)

      # The same for each voice.
      T::Sig::WithoutRuntime.sig { returns(T::Hash[Symbol, Float]) }
      def scores = steps.transform_values { |kinds| share(kinds) }

      # Voice => :sung, :lost, :jumped or :cut for each step that the tab has a part in.
      T::Sig::WithoutRuntime.sig { returns(T::Hash[Symbol, Steps]) }
      def steps
        @steps ||= T.let(
          voices.to_h { |voice, notes|
            [voice, notes.each_cons(2).filter_map { |one, other| kind(voice, T.must(one), T.must(other)) }]
          },
          T.nilable(T::Hash[Symbol, Steps])
        )
      end

      # What the song has for each of them.
      T::Sig::WithoutRuntime.sig { returns(T::Hash[Symbol, T::Array[Span]]) }
      def voices
        @voices ||= T.let(found, T.nilable(T::Hash[Symbol, T::Array[Span]]))
      end

      private

      T::Sig::WithoutRuntime.sig { params(kinds: Steps).returns(Float) }
      def share(kinds) = kinds.empty? ? 1.0 : kinds.count(:sung).fdiv(kinds.size)

      T::Sig::WithoutRuntime.sig { returns(T::Hash[Symbol, T::Array[Span]]) }
      def found
        tune, *others = @song.tracks.map { |track|
          track.map { |start, stop, pitch| [start.to_i, stop.to_i, pitch] }
        }
        others = others.flatten(1).sort
        measures = @song.measures
        lines = InnerLines.new(others, count: INNER, measures:)
        inner = lines.call.each_with_index.to_h { |line, index| [:"inner_#{index + 1}", line.sort] }
        {tune: T.must(tune).sort, **inner, bass: lines.bass}
      end

      # nil if the voice rests there, if the tab has neither note, or if one of them is hidden by another voice
      # that has the same note.
      T::Sig::WithoutRuntime.sig { params(voice: Symbol, one: Span, other: Span).returns(T.nilable(Symbol)) }
      def kind(voice, one, other)
        return if other.first - one[1] > REST

        first, second = kept[[voice, one.first]], kept[[voice, other.first]]
        return alone(first ? other : one) if first.nil? ^ second.nil?
        return if first.nil? || second.nil?
        return :jumped if leaps?(first.last - second.last, before: one.last - other.last)

        cut?(one, other, stop: first[1]) ? :cut : :sung
      end

      # A step of which the tab has one note and not this one.
      T::Sig::WithoutRuntime.sig { params(missing: Span).returns(T.nilable(Symbol)) }
      def alone(missing) = hidden?(missing) ? nil : :lost

      # Whether it goes further than it did, and further than a fifth. An arpeggio that is folded to fit a guitar
      # stays near, and is still heard as one voice.
      T::Sig::WithoutRuntime.sig { params(interval: Integer, before: Integer).returns(T::Boolean) }
      def leaps?(interval, before:) = interval.abs > [before.abs, NEAR].max

      # Whether it stops before the next note though it didn't on the piano.
      T::Sig::WithoutRuntime.sig { params(one: Span, other: Span, stop: Integer).returns(T::Boolean) }
      def cut?(one, other, stop:)
        [one[1], other.first].min - stop > LOOSE
      end

      # A voice and a tick => the note of the tab that it has there. The tune chooses first and then the bass, each the
      # nearest octave, and no two have the same, not even while it rings on.
      T::Sig::WithoutRuntime.sig { returns(T::Hash[[Symbol, Integer], Span]) }
      def kept
        @kept ||= T.let(
          begin
            taken = T.let({}, T::Hash[Span, Symbol])
            %i[tune bass].union(voices.keys).each_with_object({}) do |voice, found|
              voices.fetch(voice).each do |start, _, pitch|
                same = struck.fetch(start, []).select { |note| ((note.last - pitch) % OCTAVE).zero? }
                near = same.reject { |note| taken.key?(note) }.min_by { |note| (note.last - pitch).abs }
                near ||= held(start, pitch:, free: -> (note) { [nil, voice].include?(taken[note]) }) or next
                found[[voice, start]] = near
                taken[near] ||= voice
              end
            end
          end,
          T.nilable(T::Hash[[Symbol, Integer], Span])
        )
      end

      # A note that was struck before and still rings, if it is the same one and free to have. To hold a note is to
      # sing on.
      T::Sig::WithoutRuntime.sig {
        params(tick: Integer, pitch: Integer, free: T.proc.params(note: Span).returns(T::Boolean))
          .returns(T.nilable(Span))
      }
      def held(tick, pitch:, free: -> (_) { true })
        @names ||= T.let(
          struck.values.flatten(1).sort.group_by { |note| note.last % OCTAVE },
          T.nilable(T::Hash[Integer, T::Array[Span]])
        )
        same = @names.fetch(pitch % OCTAVE, [])
        before = same.bsearch_index { |note| note.first >= tick } || same.size
        same.first(before).last(AROUND).select { |note| note[1] > tick && free.call(note) }.min_by { |note|
          (note.last - pitch).abs
        }
      end

      # Whether the tab has its name there. Two voices that meet sound like one.
      T::Sig::WithoutRuntime.sig { params(note: Span).returns(T::Boolean) }
      def hidden?(note)
        struck.fetch(note.first, []).any? { |_, _, pitch| ((pitch - note.last) % OCTAVE).zero? } ||
          !held(note.first, pitch: note.last).nil?
      end

      # The notes of the tab in the key of the song.
      T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, T::Array[Span]]) }
      def struck
        @struck ||= T.let(
          begin
            by = shift
            @tab.spans.map { |start, stop, pitch| [start, stop, pitch - by] }.group_by(&:first)
          end,
          T.nilable(T::Hash[Integer, T::Array[Span]])
        )
      end

      # How far the tab is from the song's key: where the most of its notes are the song's.
      T::Sig::WithoutRuntime.sig { returns(Integer) }
      def shift
        names = @song.notes.to_set { |start, _, pitch| [start.to_i, pitch % OCTAVE] }
        T.must(
          (0...OCTAVE).max_by { |by|
            @tab.spans.count { |start, _, pitch| names.include?([start, (pitch - by) % OCTAVE]) }
          }
        )
      end
    end
  end
end
