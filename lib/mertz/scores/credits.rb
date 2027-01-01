# typed: strict
# frozen_string_literal: true

module Mertz
  module Scores
    # What a score says it is called and who wrote it.
    class Credits < T::Struct
      extend T::Sig

      const :title, T.nilable(String)
      const :composer, T.nilable(String)

      # Where the title may be. A song in a collection has its own name as a movement, and the collection as the work.
      TITLES = T.let(
        %w[movement-title work/work-title credit\[credit-type="title"\]/credit-words].freeze,
        T::Array[String]
      )
      COMPOSERS = T.let(
        %w[identification/creator\[@type="composer"\] credit\[credit-type="composer"\]/credit-words].freeze,
        T::Array[String]
      )

      # What notation programs write until somebody fills it in, the name of a file, and a single letter or number.
      EMPTY = %r{\A(?:title|untitled( score)?|composer( / arranger)?|music21( fragment)?|[[:ascii:]]?|.*\.(?:mscz|mscx|musicxml|xml|mxl|mid))\z}i

      T::Sig::WithoutRuntime.sig { params(document: REXML::Document).returns(Credits) }
      def self.of(document)
        new(title: first(document, places: TITLES), composer: first(document, places: COMPOSERS))
      end

      T::Sig::WithoutRuntime.sig {
        params(document: REXML::Document, places: T::Array[String]).returns(T.nilable(String))
      }
      def self.first(document, places:)
        said = places.flat_map { |place| document.root.get_elements(place).map { |element| element.text.to_s } }
        said.map { |words| words.gsub(/\s+/, " ").strip }.find { |words| !words.match?(EMPTY) }
      end

      private_class_method :first
    end
  end
end
