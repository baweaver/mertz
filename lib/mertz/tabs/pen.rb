# typed: strict
# frozen_string_literal: true

require "prawn"

# Lettering already deals with letters that the built-in fonts lack.
Prawn::Fonts::AFM.hide_m17n_warning = true

module Mertz
  module Tabs
    # Draws lines, words and the signs of notation on the pages of a PDF. All sizes are in points.
    class Pen
      extend T::Sig

      # A US Letter page.
      WIDTH = 612
      HEIGHT = 792

      # One of the fonts that every PDF reader has.
      FONT = "Helvetica"

      # The height of a figure, as a share of the font size.
      FIGURE_HEIGHT = 0.7

      BLACK = "000000"
      WHITE = "FFFFFF"

      # The quarter note in a tempo marker.
      NOTE_WIDTH = 7.0
      NOTE_HEAD = [2.1, 1.6].freeze
      NOTE_STEM = 7.5
      STEM = 0.7

      # How far along an arc the points are that it bends towards, and how much of the way to them it gets.
      ARC_BEND = 0.15
      ARC_SHARE = 0.75

      Point = T.type_alias { [Numeric, Numeric] }

      # A quarter rest as a line through these points, and the hook at its foot.
      QUARTER_REST = T.let([[-1.2, 10.0], [1.4, 6.8], [-0.9, 4.6], [1.8, 1.8]].freeze, T::Array[Point])
      QUARTER_HOOK = T.let([[1.8, 1.8], [-0.8, -0.8]].freeze, T::Array[Point])
      QUARTER_HOOK_BENDS = T.let([[-1.6, 3.4], [-2.2, 1.0]].freeze, T::Array[Point])
      QUARTER_WEIGHTS = [0.8, 1.7, 0.8].freeze

      # An eighth rest leans, with a dot and a curl for each flag.
      LEAN = T.let([[-0.2, 0.0], [2.2, 8.0]].freeze, T::Array[Point])
      CURL = 2.8
      CURL_DROP = 1.2
      LEAN_STEP = 0.8
      REST_DOT = 1.0

      # Half and whole rests are blocks on a line and below one.
      BLOCK = [5.0, 2.2].freeze
      LEDGER = 9.0
      BLOCK_Y = 5.0

      T::Sig::WithoutRuntime.sig { void }
      def initialize
        @pdf = T.let(
          Prawn::Document.new(
            page_size: [WIDTH, HEIGHT],
            margin: 0,
            skip_page_creation: true,
            info: {Creator: Engraver::MADE_BY}
          ),
          Prawn::Document
        )
      end

      T::Sig::WithoutRuntime.sig { void }
      def new_page
        @pdf.start_new_page
        @pdf.font(FONT)
      end

      T::Sig::WithoutRuntime.sig { params(y: Numeric, size: Integer).void }
      def number_pages(y:, size:)
        return if @pdf.page_count == 1

        @pdf.number_pages("<page> / <total>", {at: [0, y], width: WIDTH, align: :center, size:})
      end

      T::Sig::WithoutRuntime.sig { returns(String) }
      def to_pdf = @pdf.render

      T::Sig::WithoutRuntime.sig { params(from: Point, to: Point, width: Float, color: String).void }
      def line(from:, to:, width:, color: BLACK)
        @pdf.line_width(width)
        @pdf.stroke_color(color)
        @pdf.stroke_line(from, to)
      end

      # An arc from one point to another at the same height, with its middle so much higher.
      T::Sig::WithoutRuntime.sig { params(from: Float, to: Float, y: Float, rise: Float, width: Float).void }
      def arc(from, to:, y:, rise:, width:)
        @pdf.line_width(width)
        @pdf.stroke_color(BLACK)
        bends = [ARC_BEND, 1 - ARC_BEND].map { |share| [from + (to - from) * share, y + rise / ARC_SHARE] }
        @pdf.stroke_curve([from, y], [to, y], bounds: bends)
      end

      T::Sig::WithoutRuntime.sig { params(words: String, size: Integer, style: Symbol).returns(Float) }
      def width_of(words, size:, style: :normal)
        @pdf.width_of(Lettering.printable(words), size:, style:, kerning: false).to_f
      end

      T::Sig::WithoutRuntime.sig do
        params(words: String, x: Numeric, y: Numeric, size: Integer, style: Symbol, centered: T::Boolean).void
      end
      def text(words, x:, y:, size:, style: :normal, centered: false)
        x -= width_of(words, size:, style:) / 2 if centered
        @pdf.draw_text(Lettering.printable(words), at: [x, y], size:, style:, kerning: false)
      end

      # Text centered on a point, on a white patch that hides what is behind it.
      T::Sig::WithoutRuntime.sig { params(words: String, x: Float, y: Float, size: Integer, style: Symbol).void }
      def label(words, x:, y:, size:, style: :bold)
        width = width_of(words, size:, style:) + 1
        height = FIGURE_HEIGHT * size
        @pdf.fill_color(WHITE)
        @pdf.fill_rectangle([x - width / 2, y + height / 2], width, height)
        @pdf.fill_color(BLACK)
        text(words, x:, y: y - height / 2, size:, style:, centered: true)
      end

      # A quarter note.
      T::Sig::WithoutRuntime.sig { params(x: Float, y: Float).void }
      def quarter_note(x, y:)
        width, height = NOTE_HEAD
        @pdf.fill_ellipse([x + width, y + height], width, height)
        line(from: [x + 2 * width, y + height], to: [x + 2 * width, y + NOTE_STEM], width: STEM)
      end

      # A rest that stands on y.
      T::Sig::WithoutRuntime.sig { params(value: NoteValue, x: Float, y: Float).void }
      def rest(value, x:, y:)
        case value.name
        when "whole", "half"
          block_rest(x, y: y + BLOCK_Y, hangs: value.name == "whole")
        when "quarter"
          quarter_rest(x, y:)
        else
          short_rest(x, y:, flags: value.flags)
        end

        @pdf.fill_circle([x + BLOCK.first, y + BLOCK_Y - 1], REST_DOT - 0.2) if value.dotted
      end

      private

      T::Sig::WithoutRuntime.sig { params(x: Float, y: Float, hangs: T::Boolean).void }
      def block_rest(x, y:, hangs:)
        width, height = BLOCK
        line(from: [x - LEDGER / 2, y], to: [x + LEDGER / 2, y], width: STEM)
        @pdf.fill_rectangle([x - width / 2, hangs ? y : y + height], width, height)
      end

      T::Sig::WithoutRuntime.sig { params(x: Float, y: Float).void }
      def quarter_rest(x, y:)
        QUARTER_REST.each_cons(2).zip(QUARTER_WEIGHTS) do |(from, to), width|
          line(from: moved(T.must(from), x:, y:), to: moved(T.must(to), x:, y:), width: T.must(width))
        end

        from, to = QUARTER_HOOK
        @pdf.stroke_curve(
          moved(T.must(from), x:, y:),
          moved(T.must(to), x:, y:),
          bounds: QUARTER_HOOK_BENDS.map { |point| moved(point, x:, y:) }
        )
      end

      T::Sig::WithoutRuntime.sig { params(x: Float, y: Float, flags: Integer).void }
      def short_rest(x, y:, flags:)
        foot, head = LEAN
        line(from: moved(T.must(foot), x:, y:), to: moved(T.must(head), x:, y:), width: STEM)
        flags.times do |flag|
          right, top = moved(T.must(head), x: x - flag * LEAN_STEP, y: y - flag * CURL)
          @pdf.fill_circle([right - CURL - 1, top - 0.4], REST_DOT)
          bend = [right - CURL / 2, top - 2 * CURL_DROP]
          @pdf.stroke_curve([right - CURL - 1, top - CURL_DROP], [right, top], bounds: [bend, bend])
        end
      end

      T::Sig::WithoutRuntime.sig { params(point: Point, x: Float, y: Float).returns(Point) }
      def moved(point, x:, y:) = [x + point.first, y + point.last]
    end
  end
end
