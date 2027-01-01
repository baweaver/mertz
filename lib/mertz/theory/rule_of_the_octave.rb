# typed: strict
# frozen_string_literal: true

module Mertz
  module Theory
    # The eighteenth-century rule for putting a chord on every step of a bass scale.
    # The tonic and dominant take root position and the other degrees take
    # inversions. Going down, a few degrees change to lean into the next note.
    # https://en.wikipedia.org/wiki/Rule_of_the_octave
    module RuleOfTheOctave
      extend T::Sig

      # Scale degree => the interval from the tonic up to the chord's root, and its type.
      Table = T.type_alias { T::Hash[Integer, [Symbol, Symbol]] }

      MAJOR_UP = T.let(
        {
          1 => %i[unison major],
          2 => %i[perfect_fifth dominant7],
          3 => %i[unison major],
          4 => %i[major_second minor7],
          5 => %i[perfect_fifth major],
          6 => %i[perfect_fourth major],
          7 => %i[perfect_fifth dominant7]
        }.freeze,
        Table
      )

      MAJOR_DOWN = T.let(
        {
          1 => %i[unison major],
          2 => %i[perfect_fifth dominant7],
          3 => %i[unison major],
          4 => %i[perfect_fifth dominant7],
          5 => %i[perfect_fifth major],
          6 => %i[major_second dominant7],
          7 => %i[perfect_fifth major]
        }.freeze,
        Table
      )

      MINOR_UP = T.let(
        {
          1 => %i[unison minor],
          2 => %i[perfect_fifth dominant7],
          3 => %i[unison minor],
          4 => %i[major_second half_diminished7],
          5 => %i[perfect_fifth major],
          6 => %i[perfect_fourth minor],
          7 => %i[perfect_fifth dominant7]
        }.freeze,
        Table
      )

      MINOR_DOWN = T.let(MINOR_UP.merge(4 => %i[perfect_fifth dominant7]).freeze, Table)

      # The melodic minor's extra notes, by semitones above the tonic: a raised sixth
      # going up, a lowered seventh going down.
      MINOR_EXTRAS = T.let(
        {9 => %i[perfect_fourth major], 10 => %i[perfect_fifth minor]}.freeze,
        Table
      )

      module_function

      # A chord for each note of a bass line, given as pitch classes.
      T::Sig::WithoutRuntime.sig { params(bass: T::Array[Integer], key: Key).returns(T::Array[Chord]) }
      def harmonize(bass, key:)
        directions = Common::Neighbors.in(bass).map { |note, following| upward?(from: note, to: following) }
        # The last note keeps the direction it was reached in.
        directions << (directions.last != false)
        bass.zip(directions, bass.drop(1)).map do |note, upward, following|
          chord_on(note, key:, upward: T.must(upward), following:)
        end
      end

      T::Sig::WithoutRuntime.sig do
        params(
          pitch_class: Integer,
          key: Key,
          upward: T::Boolean,
          following: T.nilable(Integer)
        )
          .returns(Chord)
      end
      def chord_on(pitch_class, key:, upward:, following:)
        degree = key.degree(pitch_class)
        entry = table_for(key, upward:)[degree] if degree
        entry ||= MINOR_EXTRAS[(pitch_class - key.tonic_pc) % OCTAVE] if key.minor?
        return chromatic(pitch_class, key:, following:) unless entry

        interval, quality = entry
        Chord.build(root: key.tonic + Interval[interval].fifths, quality:).over(
          pitch_class,
          signature: key.signature
        )
      end

      T::Sig::WithoutRuntime.sig { params(key: Key, upward: T::Boolean).returns(Table) }
      def table_for(key, upward:)
        return upward ? MINOR_UP : MINOR_DOWN if key.minor?

        upward ? MAJOR_UP : MAJOR_DOWN
      end

      # A note from outside the key usually leads up by a semitone, so it takes the
      # dominant of the note it leads to. Otherwise it carries a diminished seventh.
      T::Sig::WithoutRuntime.sig {
        params(pitch_class: Integer, key: Key, following: T.nilable(Integer)).returns(Chord)
      }
      def chromatic(pitch_class, key:, following:)
        if following && (following - pitch_class) % OCTAVE == 1
          dominant = key.spell(following) + Interval[:perfect_fifth].fifths
          Chord.build(root: dominant, quality: :dominant7).over(pitch_class)
        else
          Chord.build(root: key.spell(pitch_class), quality: :diminished7)
        end
      end

      # The nearer way round: up to a tritone counts as going up.
      T::Sig::WithoutRuntime.sig { params(from: Integer, to: Integer).returns(T::Boolean) }
      def upward?(from:, to:) = (to - from) % OCTAVE <= OCTAVE / 2
    end
  end
end
