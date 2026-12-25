# typed: strict
# frozen_string_literal: true

require "prawn"

# printable already deals with letters that the built-in fonts lack.
Prawn::Fonts::AFM.hide_m17n_warning = true

module Mertz
  module Arranging
    # Draws a tab as a PDF: six lines, fret numbers spaced by time, stems and beams
    # for the rhythm. All sizes are in points, 72 to an inch.
    class TabPage
      extend T::Sig

      # A US Letter page.
      WIDTH = 612
      HEIGHT = 792
      MARGIN = 45

      # One of the fonts that every PDF reader has.
      FONT = "Helvetica"
      FONT_ENCODING = "Windows-1252"

      # The height of a figure, as a share of the font size.
      FIGURE_HEIGHT = 0.7

      BLACK = "000000"
      WHITE = "FFFFFF"
      GRAY = "8C8C8C"

      # Room for the letters TAB.
      LABEL_WIDTH = 14
      STRING_GAP = 7.0

      # From one line of music to the next.
      SYSTEM_HEIGHT = 91.0

      # More room for a tab with tempos and words, which go in a row of their own.
      TEMPO_ROW = 11.0

      # Room below the strings: a row for the plucking hand, and the stems.
      PLUCKING_ROW = 7
      RHYTHM_HEIGHT = 35
      HEADER_HEIGHT = 50

      # How far a crowded line may shrink.
      MOST_SQUEEZE = 0.55

      # How far the last line may grow.
      MOST_STRETCH = 1.25

      SIXTEENTH = T.let(BEAT / 4, Integer)

      # Horizontal room.
      MEASURE_START = 9.0

      # Room for a sixteenth note.
      ROOM = 10.5
      DIGIT = 4.6
      AFTER_DIGITS = 5.0

      # Room for a measure number, before what is printed beside it.
      NUMBER_WIDTH = 14.0

      # The quarter note in a tempo marker.
      NOTE_WIDTH = 5.0
      NOTE_HEAD = [2.1, 1.6].freeze
      NOTE_STEM = 7.5

      # Line weights.
      STRING_LINE = 0.4
      BAR_LINE = 0.6
      FINAL_LINE = 2.0
      FINAL_GAP = 3
      STEM = 0.7
      BEAM = 1.6

      # The rhythm under the strings.
      STEM_START = 7
      STEM_LENGTH = 14

      # Half notes have shorter stems.
      HALF_NOTE_CUT = 7
      BEAM_GAP = 3

      # A beam that reaches no other note.
      STUB = 4
      EIGHTHS_IN_COMPOUND_BEAT = 3

      TITLE_SIZE = 16
      FACTS_SIZE = 9
      FRET_SIZE = 8
      SMALL_SIZE = 7
      DOT_SIZE = 10
      PLUCKING_SIZE = 6

      # An onset, how long until the next one, and where it goes in its measure.
      class Onset < T::Struct
        const :tick, Integer
        const :length, Integer
        const :places, T::Array[Place]
        const :x, Float
      end

      # A measure with its onsets laid out.
      class Box < T::Struct
        const :measure, Measure
        const :onsets, T::Array[Onset]
        const :width, Float
      end

      # A stem under one onset.
      class Stem < T::Struct
        const :x, Float
        const :value, NoteValue
      end

      sig { params(tab: Tab).void }
      def initialize(tab)
        @tab = tab
        @pdf = T.let(
          Prawn::Document.new(page_size: [WIDTH, HEIGHT], margin: 0, skip_page_creation: true),
          Prawn::Document
        )
        # The top string of the line being drawn.
        @y = T.let(0.0, Float)

        # How the measure before was plucked.
        @pattern = T.let(nil, T.untyped)
      end

      sig { returns(String) }
      def to_pdf
        new_page
        draw_header
        lines = lines_of(@tab.measures.map { |measure| lay_out(measure) })
        lines.each { |boxes|
          draw_line(
            boxes,
            scale: scale_for(boxes, last: boxes.equal?(lines.last)),
            last: boxes.equal?(lines.last)
          )
        }
        number_pages
        @pdf.render
      end

      private

      # --- layout ------------------------------------------------------------------

      # Longer notes get more room, though not in proportion.
      sig { params(measure: Measure).returns(Box) }
      def lay_out(measure)
        steps = @tab.steps.select { |step| measure.include?(step.tick) }
        x = MEASURE_START
        x += room_for((steps.first&.tick || measure.stop) - measure.start)
        onsets = steps.each_with_index.map do |step, index|
          length = (steps[index + 1]&.tick || measure.stop) - step.tick
          onset = Onset.new(tick: step.tick, length:, places: step.shape.places, x:)
          digits = T.must(step.shape.places.map { |place| label(place, tick: step.tick).size }.max)
          x += [room_for(length), AFTER_DIGITS + DIGIT * digits].max
          onset
        end

        Box.new(measure:, onsets:, width: x)
      end

      sig { params(ticks: Integer).returns(Float) }
      def room_for(ticks) = ROOM * Math.sqrt(ticks.fdiv(SIXTEENTH))

      sig { returns(Integer) }
      def music_width = WIDTH - 2 * MARGIN - LABEL_WIDTH

      # As many measures to a line as fit.
      sig { params(boxes: T::Array[Box]).returns(T::Array[T::Array[Box]]) }
      def lines_of(boxes)
        width = T.let(0.0, Float)
        boxes
          .slice_before { |box|
            width += box.width
            full = width > music_width
            width = box.width if full
            full
          }
          .to_a
      end

      # Stretches a line to the margin, except for a short last one.
      sig { params(boxes: T::Array[Box], last: T::Boolean).returns(Float) }
      def scale_for(boxes, last:)
        scale = music_width / boxes.sum(0.0, &:width)
        last ? [scale, MOST_STRETCH].min : [scale, MOST_SQUEEZE].max
      end

      # --- drawing -----------------------------------------------------------------

      sig { void }
      def new_page
        @pdf.start_new_page
        @pdf.font(FONT)
        @y = HEIGHT - MARGIN - TITLE_SIZE.to_f
      end

      sig { void }
      def draw_header
        result = @tab.result
        middle = WIDTH / 2.0
        facts = ["Tuning #{@tab.string_names.join(" ")}", "Difficulty #{@tab.difficulty}"]
        facts << "Capo #{result.capo}" if result.capo.positive?
        lost = result.dropped.size + @tab.shed
        facts << "#{lost} notes left out" if lost.positive?
        text(@tab.title, x: middle, y: @y, size: TITLE_SIZE, bold: true, centered: true)
        text(
          facts.join("   "),
          x: middle,
          y: @y - TITLE_SIZE,
          size: FACTS_SIZE,
          centered: true
        )
        @y -= HEADER_HEIGHT + tempo_row
      end

      sig { params(boxes: T::Array[Box], scale: Float, last: T::Boolean).void }
      def draw_line(boxes, scale:, last:)
        new_page if @y - SYSTEM_HEIGHT + RHYTHM_HEIGHT < MARGIN
        left = MARGIN + LABEL_WIDTH.to_f
        draw_strings(left, right: left + boxes.sum(&:width) * scale)
        bar_line(left)
        boxes.each do |box|
          draw_box(box, left:, scale:)
          left += box.width * scale
          bar_line(left) unless last && box.equal?(boxes.last)
        end

        final_bar_line(left) if last
        @y -= SYSTEM_HEIGHT + tempo_row
      end

      # The extra room above each line of music.
      sig { returns(Float) }
      def tempo_row
        marked = @tab.tempo_marks.any? || @tab.markings.cues.any?(&:words)
        marked ? TEMPO_ROW : 0.0
      end

      sig { returns(Float) }
      def bottom = @y - (Hand::STRINGS - 1) * STRING_GAP

      sig { params(left: Float, right: Float).void }
      def draw_strings(left, right:)
        Hand::STRINGS.times do |string|
          y = bottom + string * STRING_GAP
          line(from: [left, y], to: [right, y], width: STRING_LINE, color: GRAY)
        end

        %w[B A T].each_with_index do |letter, index|
          text(
            letter,
            x: MARGIN,
            y: bottom + STRING_GAP / 2 + index * (FACTS_SIZE + 1),
            size: FACTS_SIZE,
            bold: true
          )
        end
      end

      sig { params(x: Float, width: Float).void }
      def bar_line(x, width: BAR_LINE) = line(from: [x, bottom], to: [x, @y], width:)

      sig { params(x: Float).void }
      def final_bar_line(x)
        bar_line(x - FINAL_GAP)
        bar_line(x, width: FINAL_LINE)
      end

      sig { params(box: Box, left: Float, scale: Float).void }
      def draw_box(box, left:, scale:)
        draw_number(box.measure, left:)
        draw_dynamics(box, left:, scale:)
        draw_tempos(box, left:, scale:)
        box.onsets.each { |onset| draw_frets(onset, x: left + onset.x * scale) }
        draw_plucking(box, left:, scale:)
        beats = box.onsets.group_by { |onset|
          (onset.tick - box.measure.start) / beat_of(box.measure)
        }
        beats.each_value do |beat|
          draw_rhythm(
            beat.map { |onset|
              Stem.new(x: left + onset.x * scale, value: NoteValue.nearest(onset.length))
            }
          )
        end
      end

      sig { params(measure: Measure, left: Float).void }
      def draw_number(measure, left:)
        return unless measure.number.positive?

        text(measure.number.to_s, x: left + 2, y: @y + SMALL_SIZE - 1, size: SMALL_SIZE)
      end

      # Beside the measure number, over the first note that each applies to.
      sig { params(box: Box, left: Float, scale: Float).void }
      def draw_dynamics(box, left:, scale:)
        @tab.markings.cues.each do |cue|
          dynamic = cue.dynamic
          next unless dynamic && box.measure.include?(cue.tick)

          x = left + [x_of(cue.tick, box:) * scale, NUMBER_WIDTH].max
          text(dynamic, x:, y: @y + SMALL_SIZE - 1, size: FACTS_SIZE, bold: true)
        end
      end

      # Words and tempos, in a row above the dynamics.
      sig { params(box: Box, left: Float, scale: Float).void }
      def draw_tempos(box, left:, scale:)
        words = @tab.markings.cues.select(&:words).group_by(&:tick)
        marks = @tab.tempo_marks.to_h { |tick, bpm| [tick.round, bpm.round] }
        ticks = (words.keys | marks.keys).select { |tick| box.measure.include?(tick) }
        ticks.sort.each do |tick|
          said = words.fetch(tick, []).map(&:words).join(", ")
          draw_tempo(said, bpm: marks[tick], x: left + x_of(tick, box:) * scale)
        end
      end

      # Where the first note from a moment on goes in its measure.
      sig { params(tick: Integer, box: Box).returns(Float) }
      def x_of(tick, box:)
        box.onsets.find { |onset| onset.tick >= tick }&.x || MEASURE_START
      end

      # Words, and then a quarter note with its number.
      sig { params(words: String, bpm: T.nilable(Integer), x: Float).void }
      def draw_tempo(words, bpm:, x:)
        y = @y + SMALL_SIZE + TEMPO_ROW - 1
        text(words, x:, y:, size: FACTS_SIZE, bold: true)
        return unless bpm

        x += @pdf.width_of("#{words}  ", size: FACTS_SIZE, style: :bold) unless words.empty?
        width, height = NOTE_HEAD
        @pdf.fill_ellipse([x + width, y + height], width, height)
        line(from: [x + 2 * width, y + height], to: [x + 2 * width, y + NOTE_STEM], width: STEM)
        text("= #{bpm}", x: x + NOTE_WIDTH + 2, y:, size: FACTS_SIZE)
      end

      # The length that beams stay inside: three eighths in 6/8 and the like.
      sig { params(measure: Measure).returns(Integer) }
      def beat_of(measure)
        compound = EIGHTHS_IN_COMPOUND_BEAT * EIGHTH
        if measure.beat_type == Bar::COMPOUND_BEAT_TYPE && (measure.length % compound).zero?
          compound
        else
          BEAT
        end
      end

      sig { params(onset: Onset, x: Float).void }
      def draw_frets(onset, x:)
        onset.places.each do |place|
          label_note(
            label(place, tick: onset.tick),
            x:,
            y: bottom + place[1] * STRING_GAP,
            size: FRET_SIZE
          )
        end
      end

      # The letters p, i, m and a below the strings, low to high. A measure that goes on with
      # the pattern of the one before it goes without.
      sig { params(box: Box, left: Float, scale: Float).void }
      def draw_plucking(box, left:, scale:)
        pattern = box.onsets.map { |onset| [onset.tick - box.measure.start, @tab.plucks[onset.tick]&.grasp] }
        same = pattern == @pattern
        @pattern = pattern
        return if same

        box.onsets.each do |onset|
          pluck = @tab.plucks[onset.tick] or next
          letters = onset.places.map { |place| place[1] }.sort.map { |string| pluck.finger(string) }
          x = left + onset.x * scale
          text(letters.join, x:, y: bottom - PLUCKING_ROW - 4, size: PLUCKING_SIZE, centered: true)
        end
      end

      # A fret number, in angle brackets for a harmonic.
      sig { params(place: Place, tick: Integer).returns(String) }
      def label(place, tick:)
        pitch, _, fret = place
        @tab.markings.harmonics.include?([tick, pitch]) ? "<#{fret}>" : fret.to_s
      end

      # Stems hang below the strings, joined by beams inside a beat.
      sig { params(stems: T::Array[Stem]).void }
      def draw_rhythm(stems)
        top = bottom - STEM_START - PLUCKING_ROW
        foot = top - STEM_LENGTH
        stems.each_with_index do |stem, index|
          value = stem.value
          next if value.name == "whole"

          start = value.name == "half" ? top - HALF_NOTE_CUT : top
          line(from: [stem.x, start], to: [stem.x, foot], width: STEM)
          text(".", x: stem.x + 2, y: foot + 1, size: DOT_SIZE, bold: true) if value.dotted
          (1..value.flags).each { |level|
            draw_beam(stems, index:, level:, y: foot + (level - 1) * BEAM_GAP)
          }
        end

        return if stems.none? { |stem| stem.value.triplet }

        middle = (T.must(stems.first).x + T.must(stems.last).x) / 2
        text("3", x: middle, y: foot - SMALL_SIZE, size: SMALL_SIZE, centered: true)
      end

      # Joins a stem to the next one. A stem with no neighbor at this level gets a stub.
      sig { params(stems: T::Array[Stem], index: Integer, level: Integer, y: Float).void }
      def draw_beam(stems, index:, level:, y:)
        x = T.must(stems[index]).x
        following = stems[index + 1]
        previous = stems[index - 1] if index.positive?
        if following && following.value.flags >= level
          line(from: [x, y], to: [following.x, y], width: BEAM)
        elsif previous.nil? || previous.value.flags < level
          line(from: [x, y], to: [previous ? x - STUB : x + STUB, y], width: BEAM)
        end
      end

      sig { void }
      def number_pages
        return if @pdf.page_count == 1

        place = {at: [0, MARGIN / 2], width: WIDTH, align: :center, size: FRET_SIZE}
        @pdf.number_pages("<page> / <total>", place)
      end

      # --- Prawn -------------------------------------------------------------------

      Point = T.type_alias { [Numeric, Numeric] }

      sig { params(from: Point, to: Point, width: Float, color: String).void }
      def line(from:, to:, width:, color: BLACK)
        @pdf.line_width(width)
        @pdf.stroke_color(color)
        @pdf.stroke_line(from, to)
      end

      sig do
        params(
          words: String,
          x: Numeric,
          y: Numeric,
          size: Integer,
          bold: T::Boolean,
          centered: T::Boolean
        )
          .void
      end
      def text(words, x:, y:, size:, bold: false, centered: false)
        style = bold ? :bold : :normal
        printed = printable(words)
        x -= @pdf.width_of(printed, size:, style:) / 2 if centered
        @pdf.draw_text(printed, at: [x, y], size:, style:, kerning: false)
      end

      # Bold text centered on a point, on a white patch that hides what is behind it.
      sig { params(words: String, x: Float, y: Float, size: Integer).void }
      def label_note(words, x:, y:, size:)
        width = @pdf.width_of(words, size:, style: :bold) + 1
        height = FIGURE_HEIGHT * size
        @pdf.fill_color(WHITE)
        @pdf.fill_rectangle([x - width / 2, y + height / 2], width, height)
        @pdf.fill_color(BLACK)
        text(words, x:, y: y - height / 2, size:, bold: true, centered: true)
      end

      # The built-in fonts only have the letters of western Europe.
      sig { params(words: String).returns(String) }
      def printable(words)
        words
          .encode(FONT_ENCODING, invalid: :replace, undef: :replace, replace: "?")
          .encode(Encoding::UTF_8)
      end
    end
  end
end
