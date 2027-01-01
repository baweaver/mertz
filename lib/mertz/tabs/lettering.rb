# typed: strict
# frozen_string_literal: true

module Mertz
  module Tabs
    # Words in the letters that the fonts of every PDF reader have, which are those of western Europe.
    # Cyrillic is spelled in Latin letters, accents that are missing go, and so does what is left.
    module Lettering
      extend T::Sig

      ENCODING = "Windows-1252"

      # The usual English spelling of Russian and Ukrainian letters.
      LATIN = T.let(
        {
          "а" => "a",
          "б" => "b",
          "в" => "v",
          "г" => "g",
          "д" => "d",
          "е" => "e",
          "ё" => "yo",
          "ж" => "zh",
          "з" => "z",
          "и" => "i",
          "й" => "y",
          "к" => "k",
          "л" => "l",
          "м" => "m",
          "н" => "n",
          "о" => "o",
          "п" => "p",
          "р" => "r",
          "с" => "s",
          "т" => "t",
          "у" => "u",
          "ф" => "f",
          "х" => "kh",
          "ц" => "ts",
          "ч" => "ch",
          "ш" => "sh",
          "щ" => "shch",
          "ы" => "y",
          "э" => "e",
          "ю" => "yu",
          "я" => "ya",
          "і" => "i",
          "ї" => "yi",
          "є" => "ye",
          "ґ" => "g",
          "ł" => "l",
          "đ" => "d",
          "ı" => "i",
          "♭" => "b",
          "♯" => "#"
        }.freeze,
        T::Hash[String, String]
      )

      # What stood between words that are gone, such as a dash.
      LOOSE_ENDS = /\A[\s\-–—,:;\/]+|[\s\-–—,:;\/]+\z/

      class << self
        extend T::Sig

        # Empty if none of it can be printed.
        T::Sig::WithoutRuntime.sig { params(words: String).returns(String) }
        def printable(words)
          whole = words.scrub("").unicode_normalize(:nfc)
          return whole if has?(whole)

          spelled = whole.each_char.map { |letter| spell(letter) }.join
          said = spelled.squeeze(" ").gsub(LOOSE_ENDS, "")
          said.match?(/[[:alnum:]]/) ? said : ""
        end

        private

        # Whether the fonts have all of it.
        T::Sig::WithoutRuntime.sig { params(words: String).returns(T::Boolean) }
        def has?(words)
          words.encode(ENCODING)
          true
        rescue EncodingError
          false
        end

        T::Sig::WithoutRuntime.sig { params(letter: String).returns(String) }
        def spell(letter)
          return letter if has?(letter)

          small = letter.downcase
          latin = LATIN[small]
          return small == letter ? latin : latin.capitalize if latin

          plain = letter.unicode_normalize(:nfd)[0]
          has?(plain) ? plain : ""
        end
      end
    end
  end
end
