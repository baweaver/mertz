# typed: strict
# frozen_string_literal: true

module Mertz
  module Songs
    # Who plays a track, by what the file says: its name, and the sound that it asks for.
    class Player
      extend T::Sig

      # What a part for a hand or two is called, in the languages of common scores. LilyPond files often name the
      # hands and not the instrument.
      KEYS = /piano|klav|clav|keyboard|cembalo|harpsi|organ|orgel|orgue|harp|hand|pedal|\b[rl]h\b|\bm[dg]\b/i
      PLUCKED = /guitar|gitar|chitarra|\b(lute|laute|luth)\b|ukulele|mandolin|banjo/i

      # A tenor is a singer, but not with the name of an instrument behind it.
      SINGER = /\b(voice|vocals?|voix|voce|voz|sing(er|stimme)|gesang|canto|chant)\b
        |\b(soprano?|mezzo|tenor|bar[iy]tone?)\b(?!\W*(sax|recorder|clarinet|horn|trombone|guitar|viol))/ix
      INSTRUMENT = /viol|bratsche|cello|(contra|kontra|double.)bass|flut|flöt|oboe|haut-?bois|clarin|klarin|\bsax|horn|trumpet|trompet|trombone|bassoon|fagott|recorder/i

      # What nobody would call the right hand of a piano, unless the sound says so.
      TUNE = /\bmel(ody|odie|staff)?\b/i

      NAMED = T.let(
        {plucked: PLUCKED, singer: SINGER, instrument: INSTRUMENT, keys: KEYS}.freeze,
        T::Hash[Symbol, Regexp]
      )

      # The sounds of General MIDI, counted from 0: pianos and bells, organs and the harp, then guitars, then choirs, and then
      # what plays one note at a time.
      SOUNDS = T.let(
        {
          keys: [0..23, 46..46],
          plucked: [24..31],
          singer: [52..54],
          instrument: [40..43, 56..61, 64..79]
        }.freeze,
        T::Hash[Symbol, T::Array[T::Range[Integer]]]
      )

      T::Sig::WithoutRuntime.sig { returns(T.nilable(String)) }
      attr_reader :name

      # A sound of General MIDI, counted from 0.
      T::Sig::WithoutRuntime.sig { returns(T.nilable(Integer)) }
      attr_reader :sound

      # Whether there are words under its notes.
      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      attr_reader :words

      # Not a T::Struct, since a song that is copied with something else in it would take that apart.
      T::Sig::WithoutRuntime.sig { params(name: T.nilable(String), sound: T.nilable(Integer), words: T::Boolean).void }
      def initialize(name: nil, sound: nil, words: false)
        @name = name
        @sound = sound
        @words = words
      end

      # Whether it is a :singer, an :instrument that plays one note at a time, :keys or :plucked. Nil if nothing says so.
      # A name says it more surely than a sound, since files let an oboe play what is sung.
      T::Sig::WithoutRuntime.sig { returns(T.nilable(Symbol)) }
      def kind
        named, _ = NAMED.find { |_, names| names.match?(name.to_s) }
        named || sounding || (:instrument if TUNE.match?(name.to_s))
      end

      private

      T::Sig::WithoutRuntime.sig { returns(T.nilable(Symbol)) }
      def sounding
        number = sound or return
        SOUNDS.find { |_, ranges| ranges.any? { |range| range.cover?(number) } }&.first
      end
    end
  end
end
