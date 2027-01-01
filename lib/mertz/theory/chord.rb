# typed: strict
# frozen_string_literal: true

module Mertz
  module Theory
    # What makes a chord major, minor and so on. tones maps semitones above the root
    # to steps on the line of fifths. kind is MusicXML's name for the chord type.
    class Quality < T::Struct
      extend T::Sig
      include Common::Value

      const :symbol, String
      const :label, String
      const :kind, String
      const :tones, T::Hash[Integer, Integer]

      T::Sig::WithoutRuntime.sig { override.returns(T::Array[T.untyped]) }
      def contents = [symbol, tones]

      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def minor? = tones.key?(Interval[:minor_third].semitones)
    end

    QUALITIES = T.let(
      {
        major: Quality.new(
          symbol: "",
          label: "major",
          kind: "major",
          tones: {0 => 0, 4 => 4, 7 => 1}
        ),
        minor: Quality.new(
          symbol: "m",
          label: "minor",
          kind: "minor",
          tones: {0 => 0, 3 => -3, 7 => 1}
        ),
        dominant7: Quality.new(
          symbol: "7",
          label: "dominant seventh",
          kind: "dominant",
          tones: {0 => 0, 4 => 4, 7 => 1, 10 => -2}
        ),
        major7: Quality.new(
          symbol: "maj7",
          label: "major seventh",
          kind: "major-seventh",
          tones: {0 => 0, 4 => 4, 7 => 1, 11 => 5}
        ),
        minor7: Quality.new(
          symbol: "m7",
          label: "minor seventh",
          kind: "minor-seventh",
          tones: {0 => 0, 3 => -3, 7 => 1, 10 => -2}
        ),
        diminished: Quality.new(
          symbol: "dim",
          label: "diminished",
          kind: "diminished",
          tones: {0 => 0, 3 => -3, 6 => -6}
        ),
        diminished7: Quality.new(
          symbol: "dim7",
          label: "diminished seventh",
          kind: "diminished-seventh",
          tones: {0 => 0, 3 => -3, 6 => -6, 9 => -9}
        ),
        half_diminished7: Quality.new(
          symbol: "m7b5",
          label: "half-diminished seventh",
          kind: "half-diminished",
          tones: {0 => 0, 3 => -3, 6 => -6, 10 => -2}
        ),
        augmented: Quality.new(
          symbol: "aug",
          label: "augmented",
          kind: "augmented",
          tones: {0 => 0, 4 => 4, 8 => 8}
        ),
        suspended4: Quality.new(
          symbol: "sus4",
          label: "suspended fourth",
          kind: "suspended-fourth",
          tones: {0 => 0, 5 => -1, 7 => 1}
        ),
        suspended2: Quality.new(
          symbol: "sus2",
          label: "suspended second",
          kind: "suspended-second",
          tones: {0 => 0, 2 => 2, 7 => 1}
        ),
        major6: Quality.new(
          symbol: "6",
          label: "added sixth",
          kind: "major-sixth",
          tones: {0 => 0, 4 => 4, 7 => 1, 9 => 3}
        ),
        minor6: Quality.new(
          symbol: "m6",
          label: "minor added sixth",
          kind: "minor-sixth",
          tones: {0 => 0, 3 => -3, 7 => 1, 9 => 3}
        ),
        minor_major7: Quality.new(
          symbol: "m(maj7)",
          label: "minor with a major seventh",
          kind: "major-minor",
          tones: {0 => 0, 3 => -3, 7 => 1, 11 => 5}
        ),
        dominant9: Quality.new(
          symbol: "9",
          label: "dominant ninth",
          kind: "dominant-ninth",
          tones: {0 => 0, 4 => 4, 7 => 1, 10 => -2, 2 => 2}
        ),
        augmented7: Quality.new(
          symbol: "aug7",
          label: "augmented seventh",
          kind: "augmented-seventh",
          tones: {0 => 0, 4 => 4, 8 => 8, 10 => -2}
        ),
        power: Quality.new(symbol: "5", label: "power chord", kind: "power", tones: {0 => 0, 7 => 1})
      }.freeze,
      T::Hash[Symbol, Quality]
    )

    # One note of a chord, by its distance above the root and its spelling.
    class ChordTone < T::Struct
      extend T::Sig

      const :semitones, Integer
      const :fifths, Integer

      T::Sig::WithoutRuntime.sig { returns(Integer) }
      def pitch_class = Fifths.pitch_class(fifths)

      T::Sig::WithoutRuntime.sig { returns(Symbol) }
      def role
        case semitones
        when 0
          :root
        when 1, 2
          :ninth
        when 3, 4
          :third
        when 5
          :fourth
        when 6, 7, 8
          :fifth
        else
          :seventh
        end
      end

      # The root and the fifth can go: the bass or the context supplies them.
      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def essential? = !%i[root fifth].include?(role)

      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def altered_fifth? = role == :fifth && semitones != Interval[:perfect_fifth].semitones
    end

    # A chord symbol. `root` and `bass` are positions on the line of fifths.
    class Chord < T::Struct
      extend T::Sig
      include Common::Value

      const :root, Integer
      const :quality, Quality
      const :bass, Integer

      # What may follow the root in a chord symbol, besides each quality's own symbol.
      SYMBOLS = T.let(
        {
          "M" => :major,
          "maj" => :major,
          "min" => :minor,
          "-" => :minor,
          "M7" => :major7,
          "Δ" => :major7,
          "min7" => :minor7,
          "-7" => :minor7,
          "°" => :diminished,
          "o" => :diminished,
          "°7" => :diminished7,
          "o7" => :diminished7,
          "ø" => :half_diminished7,
          "ø7" => :half_diminished7,
          "+" => :augmented,
          "+7" => :augmented7,
          "sus" => :suspended4
        }.freeze,
        T::Hash[String, Symbol]
      )

      # Longer names: Chord["C", :minor_seventh], Chord["C", :min7]. The endings
      # _seventh, _7th, 7th and _7 are read as 7 before the lookup.
      NAMES = T.let(
        {
          "pow" => :power,
          "fifth" => :power,
          "5th" => :power,
          "dominant7" => :dominant7,
          "dom7" => :dominant7,
          "minor7" => :minor7,
          "diminished7" => :diminished7,
          "augmented7" => :augmented7,
          "major7" => :major7,
          "half_dim7" => :half_diminished7
        }.freeze,
        T::Hash[String, Symbol]
      )

      SYMBOL = T.let(%r{\A([A-G][#♯b♭]*)([^/]*)(?:/([A-G][#♯b♭]*))?\z}, Regexp)

      class << self
        extend T::Sig

        T::Sig::WithoutRuntime.sig do
          params(
            root: T.any(String, Symbol, Pitch, PitchClass),
            name: T.any(String, Symbol)
          )
            .returns(Chord)
        end
        def [](root, name = :major)
          short = name.to_s.sub(/_?(seventh|7th|7)\z/, "7")
          key = quality_named(name.to_s) ||
            quality_named(short) or
            raise(Error, "Don't know the chord type '#{name}'")
          build(root: PitchClass[root].fifths, quality: key)
        end

        T::Sig::WithoutRuntime.sig {
          params(root: Integer, quality: T.any(Symbol, Quality), bass: Integer).returns(Chord)
        }
        def build(root:, quality:, bass: root)
          quality = QUALITIES.fetch(quality) if quality.is_a?(Symbol)
          new(root:, quality:, bass:)
        end

        T::Sig::WithoutRuntime.sig { params(text: String).returns(Chord) }
        def parse(text)
          match = SYMBOL.match(text.strip) or
            raise(Error, "Can't read the chord '#{text}'. Use symbols such as Am7 or D7/F#.")

          symbol = match[2].to_s.tr("♯♭", "#b")
          quality = quality_named(symbol) or
            raise(
              Error,
              "Don't know the chord type '#{symbol}' in '#{text}'"
            )
          root = Fifths.parse(match[1].to_s)
          bass = match[3]
          build(root:, quality:, bass: bass ? Fifths.parse(bass) : root)
        end

        # The simplest chord that contains exactly these pitch classes, if there is one.
        T::Sig::WithoutRuntime.sig do
          params(
            pitch_classes: T::Array[Integer],
            bass: T.nilable(Integer),
            signature: Integer
          )
            .returns(T.nilable(Chord))
        end
        def identify(pitch_classes, bass: nil, signature: 0)
          wanted = pitch_classes.uniq.sort
          lowest = bass || T.must(wanted.first)
          matches = QUALITIES
            .values
            .flat_map { |quality|
              wanted.map { |pitch_class|
                build(root: Fifths.nearest(pitch_class, signature:), quality:)
              }
            }
            .select { |chord| chord.pitch_classes.sort == wanted }
          named = matches.find { |chord| chord.root_pc == lowest } || matches.first
          named&.over(lowest, signature:)
        end

        # The third of the major, minor or diminished chord that is in these pitch classes, with the lowest note first, or nil.
        # It is what makes a chord sound happy or sad, so it is the last one to leave out.
        T::Sig::WithoutRuntime.sig { params(names: T::Array[Integer]).returns(T.nilable(Integer)) }
        def third_in(names)
          names.uniq.each do |root|
            above = names.map { |name| (name - root) % OCTAVE }
            third = [4, 3].find { |step|
              above.include?(step) && (above.include?(7) || (step == 3 && above.include?(6)))
            }
            return (root + third) % OCTAVE if third
          end

          nil
        end

        # The chord whose tones have exactly these names, with the first as its root.
        T::Sig::WithoutRuntime.sig { params(notes: T::Array[PitchClass]).returns(T.nilable(Chord)) }
        def spelled(notes)
          root = T.must(notes.first).fifths
          names = notes.map(&:fifths).sort
          QUALITIES.keys.map { |quality| build(root:, quality:) }.find { |chord|
            chord.tones.map(&:fifths).sort == names
          }
        end

        private

        T::Sig::WithoutRuntime.sig { params(name: String).returns(T.nilable(Symbol)) }
        def quality_named(name)
          return name.to_sym if QUALITIES.key?(name.to_sym)

          SYMBOLS[name] ||
            NAMES[name] ||
            QUALITIES.keys.find { |key| QUALITIES.fetch(key).symbol == name }
        end
      end

      T::Sig::WithoutRuntime.sig { override.returns(T::Array[T.untyped]) }
      def contents = [root, quality, bass]

      # Swaps one tone for another, for suspensions and other passing sonorities that
      # have no symbol of their own. drop is a pitch class, or nil to drop nothing.
      # add is a position on the line of fifths.
      T::Sig::WithoutRuntime.sig { params(drop: T.nilable(Integer), add: Integer, symbol: String).returns(Chord) }
      def altering(drop:, add:, symbol:)
        kept = quality.tones.reject { |semitones, _| (root_pc + semitones) % OCTAVE == drop }
        semitones = (Fifths.pitch_class(add) - root_pc) % OCTAVE
        altered = Quality.new(
          symbol: quality.symbol + symbol,
          label: quality.label,
          kind: quality.kind,
          tones: kept.merge(semitones => add - root)
        )
        Chord.new(root:, quality: altered, bass:)
      end

      T::Sig::WithoutRuntime.sig { params(pitch_class: Integer, signature: Integer).returns(Chord) }
      def over(pitch_class, signature: 0)
        bass = tone(pitch_class)&.fifths || Fifths.nearest(pitch_class, signature:)
        Chord.new(root:, quality:, bass:)
      end

      T::Sig::WithoutRuntime.sig { returns(Integer) }
      def root_pc = Fifths.pitch_class(root)

      T::Sig::WithoutRuntime.sig { returns(Integer) }
      def bass_pc = Fifths.pitch_class(bass)

      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def inverted? = bass != root

      T::Sig::WithoutRuntime.sig { returns(T::Array[ChordTone]) }
      def tones
        quality.tones.map { |semitones, steps| ChordTone.new(semitones:, fifths: root + steps) }
      end

      T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
      def pitch_classes = quality.tones.keys.map { |semitones| (root_pc + semitones) % OCTAVE }

      T::Sig::WithoutRuntime.sig { params(pitch_class: Integer).returns(T::Boolean) }
      def include?(pitch_class) = pitch_classes.include?(pitch_class)

      T::Sig::WithoutRuntime.sig { params(pitch_class: Integer).returns(T.nilable(ChordTone)) }
      def tone(pitch_class) = tones.find { |tone| tone.pitch_class == pitch_class }

      T::Sig::WithoutRuntime.sig { params(midi: Integer, signature: Integer).returns(Pitch) }
      def spell(midi, signature: 0)
        Pitch.new(
          midi:,
          fifths: tone(midi % OCTAVE)&.fifths ||
            Fifths.nearest(midi % OCTAVE, signature:)
        )
      end

      T::Sig::WithoutRuntime.sig { returns(String) }
      def to_s
        name = Fifths.spell(root) + quality.symbol
        inverted? ? "#{name}/#{Fifths.spell(bass)}" : name
      end
    end
  end
end
