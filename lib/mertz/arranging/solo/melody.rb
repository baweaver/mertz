# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Solo
      # What the tune has at a moment. Each note of an accompaniment asks for that several times, so the answers are
      # remembered.
      class Melody
        extend T::Sig

        sig { params(notes: Line).void }
        def initialize(notes)
          @notes = notes
          @struck = T.let(notes.group_by(&:start), T::Hash[Integer, Line])
          @strikes = T.let(notes.to_set { |note| [note.start, note.pitch] }, T::Set[Strike])
          @sounding = T.let({}, T::Hash[Integer, T.nilable(Sounding)])
          @heard = T.let({}, T::Hash[Integer, T.nilable(Sounding)])
        end

        sig { returns(Line) }
        attr_reader :notes

        # Every note, as when it starts and its pitch.
        sig { returns(T::Set[Strike]) }
        attr_reader :strikes

        # The pitches that it strikes there.
        sig { params(tick: Integer).returns(T::Array[Integer]) }
        def struck_at(tick) = @struck.fetch(tick, []).map(&:pitch)

        # The note that sounds there.
        sig { params(tick: Integer).returns(T.nilable(Sounding)) }
        def at(tick)
          @sounding.fetch(tick) { @sounding[tick] = @notes.reverse_each.find { |note| note.at?(tick) } }
        end

        # The same, or one that has just stopped, which the ear still has.
        sig { params(tick: Integer).returns(T.nilable(Sounding)) }
        def heard_at(tick)
          @heard.fetch(tick) {
            @heard[tick] = @notes.reverse_each.find { |note| note.start <= tick && note.stop > tick - BEAT }
          }
        end
      end
    end
  end
end
