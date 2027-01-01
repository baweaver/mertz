# typed: strict
# frozen_string_literal: true

require "rexml/document"

module Mertz
  module Scores
    # The little that Writer and Tabs::Engraver share when they build MusicXML with REXML.
    module MusicXml
      extend T::Sig

      Text = T.type_alias { T.nilable(T.any(String, Integer)) }

      # Adds an element with some text in it, and returns the element.
      T::Sig::WithoutRuntime.sig do
        params(
          parent: REXML::Element,
          name: String,
          value: Text,
          attributes: T::Hash[String, String]
        )
          .returns(REXML::Element)
      end
      def self.add(parent, name:, value: nil, attributes: {})
        element = parent.add_element(name, attributes)
        element.text = value.to_s if value
        element
      end

      # An empty document that writes double quotes, as notation programs do.
      T::Sig::WithoutRuntime.sig { returns(REXML::Document) }
      def self.document
        document = REXML::Document.new(nil, attribute_quote: :quote, prologue_quote: :quote)
        document << REXML::XMLDecl.new("1.0", "UTF-8")
        document << REXML::Text.new("\n")
        document
      end
    end
  end
end
