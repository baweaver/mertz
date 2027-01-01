# typed: strict
# frozen_string_literal: true

module Mertz
  module Scores
    class Signs
      # Something printed over a measure, and whether it is one of the signs. Programs write each as words, as a
      # symbol, or as an attribute that only their playback reads.
      class Direction < T::Struct
        extend T::Sig

        DA_CAPO = T.let(/\bD\. ?C\b|\bda capo\b/i, Regexp)
        DAL_SEGNO = T.let(/\bD\. ?S\b|\bdal segno\b/i, Regexp)
        TO_CODA = T.let(/\bto coda\b/i, Regexp)

        # Alone, since "poco a poco più lento al fine" is only about the tempo.
        CODA = T.let(/\A\W*coda\W*\z/i, Regexp)
        FINE = T.let(/\A\W*fine\W*\z/i, Regexp)

        const :words, String

        # The names of the symbols, and of what the playback is told.
        const :symbols, T::Array[String]
        const :asked, T::Array[String]

        # From a direction, or a sound that stands alone.
        T::Sig::WithoutRuntime.sig { params(element: REXML::Element).returns(Direction) }
        def self.read(element)
          inside = element.children.grep(REXML::Element)
          printed = inside
            .select { |one| one.name == "direction-type" }
            .flat_map { |one| one.children.grep(REXML::Element) }
          words, symbols = printed.partition { |one| one.name == "words" }
          sound = element.name == "sound" ? element : inside.find { |one| one.name == "sound" }
          new(
            words: words.map { |one| one.text.to_s }.join(" "),
            symbols: symbols.map(&:name),
            asked: sound ? sound.attributes.keys.reject { |name| sound.attributes[name] == "no" } : []
          )
        end

        # The jump that it asks for at the end of its measure.
        T::Sig::WithoutRuntime.sig { params(index: Integer).returns(T.nilable(Jump)) }
        def jump(index)
          to_segno = asked.include?("dalsegno") || words.match?(DAL_SEGNO)
          return unless to_segno || asked.include?("dacapo") || words.match?(DA_CAPO)

          Jump.new(index:, to_segno:, aim: words.downcase[/\b(?:fine|coda)\b/]&.to_sym)
        end

        T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
        def fine? = asked.include?("fine") || words.match?(FINE)

        T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
        def segno? = [*asked, *symbols].include?("segno")

        T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
        def to_coda? = asked.include?("tocoda") || words.match?(TO_CODA)

        T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
        def coda? = !to_coda? && ([*asked, *symbols].include?("coda") || words.match?(CODA))
      end
    end
  end
end
