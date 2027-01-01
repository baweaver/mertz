# typed: strict
# frozen_string_literal: true

module Mertz
  module Theory
    # tonic is a position on the line of fifths, mode is :major or :minor.
    class Key < T::Struct
      extend T::Sig
      include Common::Value

      const :tonic, Integer
      const :mode, Symbol

      # Krumhansl and Kessler's ratings of how well each pitch class fits a key,
      # starting from the tonic. The key whose profile correlates best wins.
      # https://doi.org/10.1037/0033-295X.89.4.334
      PROFILES = T.let(
        {
          major: [6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88],
          minor: [6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17]
        }.freeze,
        T::Hash[Symbol, T::Array[Float]]
      )

      # What a root counts for among the tones of a chord, and the last root again.
      ROOT_WEIGHT = 1.5
      LAST_ROOT_WEIGHT = 0.5

      NAME = T.let(/\A([A-Ga-g][#♯b♭]*)\s*(major|maj|minor|min|m|)\z/, Regexp)

      class << self
        extend T::Sig

        # "G", "Em", "A minor", or a small letter alone for minor: "e".
        T::Sig::WithoutRuntime.sig { params(text: String).returns(Key) }
        def parse(text)
          match = NAME.match(text.strip) or
            raise(
              Error,
              "Can't read the key '#{text}'. Use names such as G or Em."
            )

          name, word = match[1].to_s, match[2].to_s
          minor = %w[m min minor].include?(word) || (word.empty? && name.match?(/\A[a-g]/))
          new(tonic: Fifths.parse(name), mode: minor ? :minor : :major)
        end

        # Weights is twelve durations, one for each pitch class from C.
        T::Sig::WithoutRuntime.sig { params(weights: T::Array[Float], signature: Integer).returns(Key) }
        def from_weights(weights, signature: 0)
          majors = (0...OCTAVE).map { |tonic|
            new(tonic: Fifths.nearest(tonic, signature:), mode: :major)
          }
          minors = (0...OCTAVE).map { |tonic|
            new(tonic: Fifths.nearest(tonic, signature: signature + 1), mode: :minor)
          }
          best = (majors + minors).max_by { |key|
            correlation(weights: weights.rotate(key.tonic_pc), profile: PROFILES.fetch(key.mode))
          }
          T.must(best)
        end

        T::Sig::WithoutRuntime.sig { params(notes: T::Array[Scores::Note], signature: Integer).returns(Key) }
        def of(notes, signature: 0)
          weights = Array.new(OCTAVE, 0.0)
          notes.each { |note| weights[note.pitch.pitch_class] += note.duration.to_f }
          from_weights(weights, signature:)
        end

        # The key that best explains a handful of chords, leaning toward the last one.
        T::Sig::WithoutRuntime.sig { params(chords: T::Array[Chord]).returns(Key) }
        def around(chords)
          weights = Array.new(OCTAVE, 0.0)
          chords.flat_map(&:tones).each { |tone|
            weights[tone.pitch_class] += tone.role == :root ? ROOT_WEIGHT : 1.0
          }
          roots = chords.map(&:root)
          weights[T.must(chords.last).root_pc] += LAST_ROOT_WEIGHT
          from_weights(weights, signature: (T.must(roots.min) + T.must(roots.max)) / 2)
        end

        private

        # Pearson's correlation between two lists of twelve numbers.
        T::Sig::WithoutRuntime.sig { params(weights: T::Array[Float], profile: T::Array[Float]).returns(Float) }
        def correlation(weights:, profile:)
          weights, profile = centered(weights), centered(profile)
          spread = Math.sqrt(
            weights.sum { |weight| weight ** 2 } * profile.sum { |rating| rating ** 2 }
          )
          return 0.0 if spread.zero?

          weights.zip(profile).sum { |weight, rating| weight * T.must(rating) } / spread
        end

        T::Sig::WithoutRuntime.sig { params(numbers: T::Array[Float]).returns(T::Array[Float]) }
        def centered(numbers)
          mean = numbers.sum / numbers.size
          numbers.map { |number| number - mean }
        end
      end

      T::Sig::WithoutRuntime.sig { override.returns(T::Array[T.untyped]) }
      def contents = [tonic, mode]

      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def minor? = mode == :minor

      T::Sig::WithoutRuntime.sig { returns(Integer) }
      def signature = minor? ? tonic + Interval[:minor_third].fifths : tonic

      T::Sig::WithoutRuntime.sig { returns(Integer) }
      def tonic_pc = Fifths.pitch_class(tonic)

      # The scale as pitch classes. Minor uses the harmonic form.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
      def scale = degrees.map { |step| Fifths.pitch_class(tonic + step) }

      # 1 for the tonic up to 7 for the leading tone, or nil outside the scale.
      T::Sig::WithoutRuntime.sig { params(pitch_class: Integer).returns(T.nilable(Integer)) }
      def degree(pitch_class) = scale.index(pitch_class)&.succ

      # The scale as a line uses it: minor raises its sixth and seventh on the way up
      # and lowers them on the way down.
      T::Sig::WithoutRuntime.sig { params(up: T::Boolean).returns(T::Array[Integer]) }
      def line(up:)
        return scale unless minor?

        steps = Scale::STEPS.fetch(up ? :melodic_minor : :natural_minor)
        steps.map { |step| Fifths.pitch_class(tonic + step) }
      end

      T::Sig::WithoutRuntime.sig { params(pitch_class: Integer).returns(Integer) }
      def spell(pitch_class)
        step = degrees.find { |fifths| Fifths.pitch_class(tonic + fifths) == pitch_class }
        step ? tonic + step : Fifths.nearest(pitch_class, signature:)
      end

      T::Sig::WithoutRuntime.sig { returns(String) }
      def to_s = "#{Fifths.spell(tonic)} #{mode}"

      private

      # Scale degrees as steps on the line of fifths.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
      def degrees = Scale::STEPS.fetch(minor? ? :harmonic_minor : :major)
    end
  end
end
