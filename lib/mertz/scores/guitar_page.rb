# typed: strict
# frozen_string_literal: true

module Mertz
  module Scores
    # Tells whether a score on a plain treble clef is guitar music, which sounds an octave lower than it is written.
    #
    # Most files say so, with a small 8 under the clef or a transposition. For those that don't, a name or a sound decides.
    # Where a part has neither, only a guitar has a thumb: on one treble staff, notes more than an octave apart
    # sound together all the time, down to the open strings. One hand of a pianist does that now and then, and an
    # instrument with one voice never. A wrong answer moves everything by an octave, so in any doubt the answer is no.
    class GuitarPage
      extend T::Sig

      # A guitar in the languages of common scores, and what is called a guitar and written in another way.
      GUITAR = /g[iu][iy]?tar|gitaar|chitarr|viol[ãa]o\b|kitara|гитар|ギター|吉他/i
      OTHERS = /bass|uku|requint/i

      # What a program calls a part that nobody named.
      NAMELESS = /\A(?:(?:music ?xml )?part|track|staff|instrument|piste|p)?[ \d]*\z/i

      # The nylon and the steel guitar of General MIDI, counted from 1 as scores do.
      SOUNDS = T.let((25..26), T::Range[Integer])

      # The lowest string as it is written, or tuned down to D, and what the lowest note of a guitar piece stays below.
      # The lowest note of a violin is a G, a half step above.
      LOWEST = T.let((50..54), T::Range[Integer])

      # The share of the moments in which notes more than an octave apart sound together. With the lowest note this knows 49
      # of 61 guitar pieces without their names, and takes none of 776 staves for a singer or one hand of a pianist for one.
      WIDE = 0.15

      T::Sig::WithoutRuntime.sig { params(document: REXML::Document, notes: T::Array[Reader::RawNote]).void }
      def initialize(document, notes)
        @root = T.let(document.root, REXML::Element)
        @notes = notes
      end

      # The notes are at the pitch that is printed.
      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def guitar?
        return false unless lowest >= LOWEST.begin && plain_treble?

        said = parts.map { |part| said_of(part) }.uniq
        return said.first == :guitar unless said == [nil]

        parts.one? && one_staff? && LOWEST.cover?(lowest) && wide >= WIDE
      end

      private

      T::Sig::WithoutRuntime.sig { returns(T::Array[REXML::Element]) }
      def parts = @root.get_elements("part-list/score-part")

      T::Sig::WithoutRuntime.sig { returns(Integer) }
      def lowest = @notes.map { |note| note.pitch.midi }.min || 0

      # Whether every staff has a treble clef and nothing says that it sounds elsewhere. Tablature may stand beside it.
      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def plain_treble?
        attributes = @root.get_elements("part/measure/attributes")
        clefs = attributes.flat_map { |one| one.get_elements("clef") }
        signs = clefs.map { |clef| clef.elements["sign"]&.text } - ["TAB"]
        signs.uniq == ["G"] &&
          clefs.none? { |clef| clef.elements["clef-octave-change"]&.text.to_i.nonzero? } &&
          attributes.none? { |one| one.elements["transpose"] }
      end

      # :guitar or :other, or nil if a part doesn't say what it is for.
      T::Sig::WithoutRuntime.sig { params(part: REXML::Element).returns(T.nilable(Symbol)) }
      def said_of(part)
        names = %w[part-name score-instrument/instrument-name].map { |place| text(part, place:) }
        return :other if names.any? { |name| name.match?(OTHERS) }
        return :guitar if names.any? { |name| name.match?(GUITAR) }
        return :other unless names.all? { |name| name.match?(NAMELESS) }

        :guitar if SOUNDS.cover?(text(part, place: "midi-instrument/midi-program").to_i)
      end

      T::Sig::WithoutRuntime.sig { params(element: REXML::Element, place: String).returns(String) }
      def text(element, place:) = element.elements[place]&.text.to_s.strip

      T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
      def one_staff? = @notes.map(&:staff).uniq.one?

      T::Sig::WithoutRuntime.sig { returns(Float) }
      def wide
        moments = @notes.group_by(&:index).values.flat_map { |bar|
          bar.map(&:offset).uniq.map { |offset| width_at(bar, offset:) }
        }
        moments.count { |width| width > OCTAVE }.fdiv(moments.size)
      end

      # Semitones from the lowest to the highest note that sounds then.
      T::Sig::WithoutRuntime.sig { params(bar: T::Array[Reader::RawNote], offset: Rational).returns(Integer) }
      def width_at(bar, offset:)
        sounding = bar.select { |note| note.offset <= offset && note.offset + note.duration > offset }
        low, high = sounding.map { |note| note.pitch.midi }.minmax
        low && high ? high - low : 0
      end
    end
  end
end
