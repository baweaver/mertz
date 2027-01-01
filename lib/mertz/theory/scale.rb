# typed: strict
# frozen_string_literal: true

module Mertz
  module Theory
    # steps are positions on the line of fifths, counted from the tonic, so every
    # scale spells itself: Ab major comes out with flats and E major with sharps.
    class Scale < T::Struct
      extend T::Sig
      include Common::Value

      const :tonic, PitchClass
      const :name, Symbol
      const :steps, T::Array[Integer]

      # Notes in a major or minor scale, and in a chord built on one of them.
      DEGREES = 7
      TRIAD = 3

      # In the order of the major scale degrees they start on.
      MODES = T.let(
        %i[ionian dorian phrygian lydian mixolydian aeolian locrian].freeze,
        T::Array[Symbol]
      )

      STEPS = T.let(
        {
          major: [0, 2, 4, -1, 1, 3, 5],
          natural_minor: [0, 2, -3, -1, 1, -4, -2],
          harmonic_minor: [0, 2, -3, -1, 1, -4, 5],
          melodic_minor: [0, 2, -3, -1, 1, 3, 5],
          major_pentatonic: [0, 2, 4, 1, 3],
          minor_pentatonic: [0, -3, -1, 1, -2],
          ionian: [0, 2, 4, -1, 1, 3, 5],
          dorian: [0, 2, -3, -1, 1, 3, -2],
          phrygian: [0, -5, -3, -1, 1, -4, -2],
          lydian: [0, 2, 4, 6, 1, 3, 5],
          mixolydian: [0, 2, 4, -1, 1, 3, -2],
          aeolian: [0, 2, -3, -1, 1, -4, -2],
          locrian: [0, -5, -3, -1, -6, -4, -2]
        }.freeze,
        T::Hash[Symbol, T::Array[Integer]]
      )

      # Scale["C", :dorian] starts on C. For D dorian from C major, see mode.
      T::Sig::WithoutRuntime.sig do
        params(
          tonic: T.any(String, Symbol, Pitch, PitchClass),
          name: T.any(String, Symbol)
        )
          .returns(Scale)
      end
      def self.[](tonic, name = :major)
        key = name.to_sym == :minor ? :natural_minor : name.to_sym
        steps = STEPS[key] or
          raise(
            Error,
            "Don't know the scale '#{name}'. Choose from: #{STEPS.keys.join(", ")}"
          )
        new(tonic: PitchClass[tonic], name: key, steps:)
      end

      T::Sig::WithoutRuntime.sig { override.returns(T::Array[T.untyped]) }
      def contents = [tonic, name]

      T::Sig::WithoutRuntime.sig { returns(T::Array[PitchClass]) }
      def notes = steps.map { |step| PitchClass.new(fifths: tonic.fifths + step) }

      T::Sig::WithoutRuntime.sig { params(note: T.any(String, Symbol, Pitch, PitchClass)).returns(T::Boolean) }
      def include?(note) = notes.any? { |own| own.enharmonic?(note) }

      # Counts from 1 and carries on into the next octave: degree 9 is degree 2.
      T::Sig::WithoutRuntime.sig { params(number: Integer).returns(PitchClass) }
      def degree(number) = T.must(notes[(number - 1) % notes.size])

      # The mode that uses this major scale's own notes: C major's dorian is D dorian.
      T::Sig::WithoutRuntime.sig { params(name: T.any(String, Symbol)).returns(Scale) }
      def mode(name)
        raise Error, "Modes come from a major scale" unless steps == STEPS[:major]

        place = MODES.index(name.to_sym) or raise(Error, "Don't know the mode '#{name}'")
        Scale[degree(place + 1), name]
      end

      # The chord on each degree, stacked in thirds. size 4 adds the sevenths.
      T::Sig::WithoutRuntime.sig { params(size: Integer).returns(T::Array[Chord]) }
      def chords(size: TRIAD)
        raise Error, "Chords need a seven-note scale" unless steps.size == DEGREES

        (1..DEGREES).map do |number|
          stack = Array.new(size) { |third| degree(number + 2 * third) }
          Chord.spelled(stack) or raise(Error, "No chord symbol for #{stack.join(" ")}")
        end
      end

      T::Sig::WithoutRuntime.sig { returns(String) }
      def to_s = "#{tonic} #{name.to_s.tr("_", " ")}"
    end
  end
end
