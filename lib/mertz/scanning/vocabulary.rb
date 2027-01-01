# typed: strict
# frozen_string_literal: true

require "json"

module Mertz
  module Scanning
    # The names of the signs, and the values that the second model chooses between. Their order is the models' own.
    module Vocabulary
      extend T::Sig

      DATA = T.let(File.expand_path("../../../data/printed_signs.json", __dir__), String)
      SIGNS = T.let(JSON.parse(File.read(DATA, encoding: "UTF-8")).fetch("names").freeze, T::Array[String])
      INDEX = T.let(SIGNS.each_with_index.to_h.freeze, T::Hash[String, Integer])

      # note_quarter is a note, and accid_sharp an accidental.
      FAMILIES = T.let(SIGNS.map { |name| name[/\A[^_]+/].to_s }.uniq.sort.freeze, T::Array[String])
      FAMILY_INDEX = T.let(FAMILIES.each_with_index.to_h.freeze, T::Hash[String, Integer])

      # The highest and lowest place on a staff that a model names, counted in lines and spaces from the middle line.
      FARTHEST = 24

      # Semitones that a note is moved by, or :key for whatever the key says.
      ALTERATIONS = T.let([:key, -2, -1, 0, 1, 2].freeze, T::Array[T.any(Symbol, Integer)])

      # So many notes in the time of so many. The first is for none, and the last for any other.
      TUPLETS = T.let(
        T
          .let([nil, [3, 2], [2, 3], [5, 4], [6, 4], [4, 3], [7, 4], nil], T::Array[T.nilable(T::Array[Integer])])
          .freeze,
        T::Array[T.nilable(T::Array[Integer])]
      )

      # What a bar begins with. Nil is for a bar that has none of its own.
      KEYS = T.let([*-7..7, nil].freeze, T::Array[T.nilable(Integer)])
      METERS = T.let(
        [
          *%w[2/2 3/2 4/2 2/4 3/4 4/4 5/4 6/4 7/4 3/8 5/8 6/8 7/8 9/8 12/8 1/4 1/8 2/8 4/8 8/8 9/4 12/16].map { |name|
            name.split("/").map(&:to_i)
          },
          nil,
          nil
        ].freeze,
        T::Array[T.nilable(T::Array[Integer])]
      )
      CLEFS = T.let(
        [
          *%w[G2 F4 C3 C4 C1 C2 C5 G1 F3 F5 G2_8b G2_8a G2_15b G2_15a F4_8b F4_8a F4_15b F4_15a perc other],
          nil
        ].freeze,
        T::Array[T.nilable(String)]
      )

      # Quarter notes that each kind of note lasts.
      LENGTHS = T.let(
        {
          "long" => 16r,
          "breve" => 8r,
          "whole" => 4r,
          "half" => 2r,
          "quarter" => 1r,
          "eighth" => 1 / 2r,
          "16th" => 1 / 4r,
          "32nd" => 1 / 8r,
          "64th" => 1 / 16r,
          "128th" => 1 / 32r,
          "256" => 1 / 64r,
          "512" => 1 / 128r
        }.freeze,
        T::Hash[String, Rational]
      )

      # Which family a sign belongs to.
      T::Sig::WithoutRuntime.sig { params(name: String).returns(String) }
      def self.family(name) = name[/\A[^_]+/].to_s

      # What comes after the family, such as quarter for note_quarter.
      T::Sig::WithoutRuntime.sig { params(name: String).returns(String) }
      def self.kind(name) = name[/_(.*)\z/m, 1].to_s
    end
  end
end
