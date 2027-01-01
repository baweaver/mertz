# typed: strict
# frozen_string_literal: true

module Mertz
  module Scanning
    # Reads each sign among the others with the second model. A dot may be a stain, and a natural says that there is a
    # sharp in the key. It sees a system with the one before and the one after it.
    class Weigher
      extend T::Sig

      # The most signs that it takes at once.
      MOST = 1024

      # What makes a yes.
      HALF = 0.5

      # What it answers, in its own words.
      ANSWERS = T.let(
        %w[real cls dots pos voice grace alter chord tie tup key time clef onset_beat onset_frac].freeze,
        T::Array[String]
      )

      T::Sig::WithoutRuntime.sig { params(files: Files).void }
      def initialize(files: Files.new)
        @model = T.let(files.model(Files::WEIGHER), T.untyped)
      end

      # What it says about every sign of a page.
      T::Sig::WithoutRuntime.sig { params(layout: Layout).returns(T::Hash[Mark, Reading]) }
      def call(layout)
        tokens = Tokens.new(layout)
        systems = tokens.marks.group_by { |mark| T.must(layout.staves[T.must(mark.staff)]).system }
        systems.each_with_object({}.compare_by_identity) do |(number, marks), readings|
          around = [number - 1, number, number + 1].flat_map { |one| systems.fetch(one, []) }
          around = marks if around.size > MOST
          around.each_slice(MOST) do |seen|
            weigh(tokens.of(seen)).each_with_index { |answer, index|
              readings[seen[index]] = answer if marks.include?(seen[index])
            }
          end
        end
      end

      private

      T::Sig::WithoutRuntime.sig { params(signs: T::Hash[Symbol, T.untyped]).returns(T::Array[Reading]) }
      def weigh(signs)
        answers = ANSWERS.zip(@model.run(ANSWERS, signs).map(&:first)).to_h
        signs.fetch(:p).first.each_index.map { |index| reading(answers.transform_values { |rows| rows[index] }) }
      end

      T::Sig::WithoutRuntime.sig { params(answers: T::Hash[String, T::Array[Float]]).returns(Reading) }
      def reading(answers)
        best = answers.transform_values { |values| T.must(values.each_with_index.max_by(&:first)).last }
        Reading.new(
          odds: yes(answers, "real"),
          chord: yes(answers, "chord") > HALF,
          tied: yes(answers, "tie") > HALF,
          chances: chances(answers),
          name: Vocabulary::SIGNS.fetch(best.fetch("cls")),
          dots: best.fetch("dots"),
          place: best.fetch("pos") - Vocabulary::FARTHEST,
          voice: best.fetch("voice") + 1,
          grace: best.fetch("grace").positive?,
          tuplet: Vocabulary::TUPLETS[best.fetch("tup")],
          alteration: T.must(Vocabulary::ALTERATIONS[best.fetch("alter")]),
          opening: opening(best)
        )
      end

      T::Sig::WithoutRuntime.sig { params(answers: T::Hash[String, T::Array[Float]], name: String).returns(Float) }
      def yes(answers, name) = Weighing.yes(T.must(answers.fetch(name).first))

      T::Sig::WithoutRuntime.sig { params(best: T::Hash[String, Integer]).returns(Opening) }
      def opening(best)
        key, clef, meter = best.values_at("key", "clef", "time")
        Opening.new(
          key: Vocabulary::KEYS[T.must(key)],
          clef: Vocabulary::CLEFS[T.must(clef)],
          meter: Vocabulary::METERS[T.must(meter)]
        )
      end

      T::Sig::WithoutRuntime.sig { params(answers: T::Hash[String, T::Array[Float]]).returns(Chances) }
      def chances(answers)
        odds = %w[tup time onset_beat onset_frac alter].map { |name| Weighing.odds(answers.fetch(name)) }
        tuplets, meters, beats, parts, alterations = odds
        Chances.new(
          tuplets: T.must(tuplets),
          meters: T.must(meters),
          beats: T.must(beats),
          parts: T.must(parts),
          alteration: T.must(T.must(alterations).max)
        )
      end
    end
  end
end
