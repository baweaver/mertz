# typed: strict
# frozen_string_literal: true

module Mertz
  module Tabs
    # Draws a tab as a PDF: six lines, fret numbers spaced by time, stems and beams
    # for the rhythm, and over them where the left hand is. All sizes are in points, 72 to an inch.
    class Page
      extend T::Sig

      WIDTH = Pen::WIDTH
      MARGIN = 45
      GRAY = "8C8C8C"

      # Room for the letters TAB.
      LABEL_WIDTH = 14
      STRING_GAP = 7.0

      # From one line of music to the next, and the least there is if that saves a page.
      SYSTEM_HEIGHT = 90.0
      LEAST_HEIGHT = 86.0

      # More room for a line with tempos and words, which go in a row of their own.
      TEMPO_ROW = 11.0

      # Room below the strings: a row for the plucking hand, and the stems.
      PLUCKING_ROW = 7
      HEADER_HEIGHT = 50

      # Where the first line of a page is, and the last one may be.
      TOP = T.let(Pen::HEIGHT - MARGIN - 16.0, Float)
      LOWEST = 101.0

      # More of it for a composer.
      COMPOSER_ROW = 13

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
      AFTER_LETTERS = 3.0

      # Room for a rest.
      REST_ROOM = 9.0

      # Room for a meter, and for the fingers of the left hand before their frets.
      METER_ROOM = 12.0
      FINGER_ROOM = 5.0

      # Words above the strings start a little before the note that they belong to.
      BEFORE_NOTE = 2.5

      # From one word above the strings to the next.
      WORD_GAP = 4.0

      # From the strings to the middle of a hairpin. That is over what stands next to the strings and under the line
      # before, so it takes no room. Where there are words up there it goes a little higher, between them.
      HAIRPIN_ROW = 15.0
      BESIDE_WORDS = 4.6

      # Line weights.
      STRING_LINE = 0.4
      BAR_LINE = 0.6
      FINAL_LINE = 2.0
      FINAL_GAP = 3
      STEM = 0.7
      BEAM = 1.6

      # A held note, and how far from the notes at both its ends the line stays.
      HOLD_LINE = 1.1
      HOLD_GAP = 4.5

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
      METER_SIZE = 15
      FACTS_SIZE = 9
      FRET_SIZE = 8
      SMALL_SIZE = 7
      DOT_SIZE = 10
      PLUCKING_SIZE = 6
      NUMBER_SIZE = 6
      FINGER_SIZE = 5

      # For a title in letters that can't be printed.
      NO_TITLE = "Guitar tab"

      # An onset, how long until the next one, and where it goes in its measure.
      class Onset < T::Struct
        const :tick, Integer
        const :length, Integer
        const :places, T::Array[Guitar::Place]
        const :x, Float
      end

      # A measure with its onsets laid out. lead is where its time begins.
      class Box < T::Struct
        extend T::Sig

        const :measure, Songs::Measure
        const :onsets, T::Array[Onset]
        const :lead, Float
        const :width, Float
        const :rests, T::Array[Holding::Rest]

        # Where a moment of it is, between the onsets around it.
        sig { params(tick: Integer).returns(Float) }
        def x_at(tick)
          places = [[measure.start, lead], *onsets.map { |onset| [onset.tick, onset.x] }, [measure.stop, width]]
          index = places.rindex { |at, _| at <= tick } || 0
          at, x = T.must(places[index])
          following, far = places[index + 1]
          return x if following.nil? || far.nil? || following == at

          x + (far - x) * (tick - at).fdiv(following - at)
        end

        # Where the first note from a moment on is.
        sig { params(tick: Integer).returns(Float) }
        def note_x(tick) = onsets.find { |onset| onset.tick >= tick }&.x || lead
      end

      # Something to print above the strings. bpm comes with a note before it.
      class Word < T::Struct
        const :said, String
        const :x, Float
        const :size, Integer
        const :style, Symbol, default: :normal
        const :bpm, T.nilable(Integer)
      end

      # A line of music with each measure in its place, and the words in the two rows above it.
      class System < T::Struct
        extend T::Sig

        const :placed, T::Array[[Box, Float]]
        const :near, T::Array[Word]
        const :far, T::Array[Word]
        const :hairpins, T::Array[Hairpins::Part]
        const :scale, Float
        const :right, Float
        const :last, T::Boolean

        # The extra room that it needs.
        sig { returns(Float) }
        def raised = far.any? ? TEMPO_ROW : 0.0

        # From the strings to the middle of its hairpins.
        sig { returns(Float) }
        def hairpin_row = far.any? ? HAIRPIN_ROW + BESIDE_WORDS : HAIRPIN_ROW
      end

      # A stem under one onset.
      class Stem < T::Struct
        const :x, Float
        const :value, NoteValue
      end

      sig { params(tab: Tab).void }
      def initialize(tab)
        @tab = tab
        @pen = T.let(Pen.new, Pen)
        signs = Signs.new(tab)
        @meters = T.let(signs.meters, T::Hash[Integer, Signs::Meter])
        @tempos = T.let(signs.tempos, T::Hash[Integer, Integer])
        @hands = T.let(LeftHand.marks(tab.steps), T::Hash[Integer, LeftHand::Mark])
        @holding = T.let(Holding.new(tab), Holding)
        @hairpins = T.let(Hairpins.new(tab), Hairpins)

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
        systems = lines.map { |boxes| system_of(boxes, last: boxes.equal?(lines.last)) }
        height = height_for(systems)
        systems.each { |system| draw_system(system, height:) }
        @pen.number_pages(y: MARGIN / 2, size: FRET_SIZE)
        @pen.to_pdf
      end

      private

      # --- layout ------------------------------------------------------------------

      # Longer notes get more room, though not in proportion.
      sig { params(measure: Songs::Measure).returns(Box) }
      def lay_out(measure)
        steps = @tab.steps.select { |step| measure.include?(step.tick) }
        lead = MEASURE_START + (@meters.key?(measure.start) ? METER_ROOM : 0)
        x = lead + room_for((steps.first&.tick || measure.stop) - measure.start)

        # Where the last mark of the left hand ends.
        free = 0.0
        onsets = steps.zip(steps.drop(1)).map do |step, following|
          x, free = beside_mark(step.tick, x:, free:)
          length = (following&.tick || measure.stop) - step.tick
          onset = Onset.new(tick: step.tick, length:, places: step.shape.places, x:)
          x += [room_for(length), room_for_digits(step), room_for_letters(step, following)].max
          onset
        end

        Box.new(measure:, onsets:, lead:, width: [x, free].max, rests: @holding.rests(measure))
      end

      # Where an onset goes that may have a mark of the left hand, and where that mark ends. free is where the last
      # one did.
      sig { params(tick: Integer, x: Float, free: Float).returns([Float, Float]) }
      def beside_mark(tick, x:, free:)
        mark = @hands[tick] or return [x, free]
        x = [x + (mark.fingers.empty? ? 0 : FINGER_ROOM), free].max
        [x, x + @pen.width_of(mark.label, size: SMALL_SIZE) + WORD_GAP]
      end

      # For the most that is printed on one string.
      sig { params(step: Guitar::Step).returns(Float) }
      def room_for_digits(step)
        labels = step.shape.places.map { |place| @tab.fret_label(place, tick: step.tick) }
        AFTER_DIGITS + DIGIT * T.must(labels.map(&:size).max)
      end

      # Between two onsets, so that the letters under them stay apart.
      sig { params(step: Guitar::Step, following: T.nilable(Guitar::Step)).returns(Float) }
      def room_for_letters(step, following)
        letters = [step, following].compact.sum { |one|
          @pen.width_of(plucking(one.tick, one.shape.places), size: PLUCKING_SIZE)
        }
        letters / 2 + AFTER_LETTERS
      end

      # The letters of the plucking hand for a chord, low to high.
      sig { params(tick: Integer, places: T::Array[Guitar::Place]).returns(String) }
      def plucking(tick, places)
        pluck = @tab.plucks[tick] or return ""
        places.map { |place| place[1] }.sort.map { |string| pluck.finger(string) }.join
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

      # --- the page ----------------------------------------------------------------

      sig { void }
      def new_page
        @pen.new_page
        @y = TOP
      end

      sig { void }
      def draw_header
        middle = WIDTH / 2.0
        title = Lettering.printable(@tab.title)
        title = NO_TITLE if title.empty?
        @pen.text(title, x: middle, y: @y, size: title_size(title), style: :bold, centered: true)
        composer = Lettering.printable(@tab.composer.to_s)
        unless composer.empty?
          @pen.text(composer, x: middle, y: @y - TITLE_SIZE, size: FACTS_SIZE, centered: true)
          @y -= COMPOSER_ROW
        end

        @pen.text(facts.join("   "), x: middle, y: @y - TITLE_SIZE, size: FACTS_SIZE, centered: true)
        @y -= HEADER_HEIGHT
      end

      # Smaller for a title that is wider than the music.
      sig { params(title: String).returns(Integer) }
      def title_size(title)
        width = @pen.width_of(title, size: TITLE_SIZE, style: :bold)
        [TITLE_SIZE, (TITLE_SIZE * music_width / width).floor].min
      end

      # What to know before playing it.
      sig { returns(T::Array[String]) }
      def facts
        result, kept = @tab.result, @tab.kept
        lost = kept ? kept.written - kept.notes : result.dropped.size + @tab.shed
        [
          "Tuning #{@tab.string_names.join(" ")}",
          "Difficulty #{@tab.difficulty}",
          ("Capo #{result.capo}" if result.capo.positive?),
          ("#{lost} notes left out" if lost.positive?)
        ].compact
      end

      # --- a line of music ---------------------------------------------------------

      sig { params(boxes: T::Array[Box], last: T::Boolean).returns(System) }
      def system_of(boxes, last:)
        scale = scale_for(boxes, last:)
        left = MARGIN + LABEL_WIDTH.to_f
        placed = boxes.map { |box|
          [box, left].tap { left += box.width * scale }
        }
        near, far = words_above(placed, scale:)
        System.new(
          placed:,
          near:,
          far:,
          hairpins: @hairpins.parts(placed, words: far, scale:) { |word| width_of(word) },
          scale:,
          right: left,
          last:
        )
      end

      # Closer together if that saves a page.
      sig { params(systems: T::Array[System]).returns(Float) }
      def height_for(systems)
        pages_at(systems, height: LEAST_HEIGHT) < pages_at(systems, height: SYSTEM_HEIGHT) ? LEAST_HEIGHT : SYSTEM_HEIGHT
      end

      sig { params(systems: T::Array[System], height: Float).returns(Integer) }
      def pages_at(systems, height:)
        y = @y
        1 +
          systems.count { |system|
            y -= system.raised
            full = y < LOWEST
            y = TOP if full
            y -= height
            full
          }
      end

      sig { params(system: System, height: Float).void }
      def draw_system(system, height:)
        @y -= system.raised
        new_page if @y < LOWEST
        draw_strings(MARGIN + LABEL_WIDTH, right: system.right)
        system.placed.each { |box, left|
          bar_line(left)
          draw_box(box, left:, scale: system.scale)
        }
        Arcs.new(@tab).draw(system, pen: @pen, y: bottom)
        system.last ? final_bar_line(system.right) : bar_line(system.right)
        system.near.each { |word| draw_word(word, y: @y + SMALL_SIZE - 1) }
        system.far.each { |word| draw_word(word, y: @y + SMALL_SIZE + TEMPO_ROW - 1) }
        system.hairpins.each { |part| Hairpins.draw(part, pen: @pen, y: @y + system.hairpin_row) }
        @y -= height
      end

      sig { returns(Float) }
      def bottom = @y - (Guitar::STRINGS - 1) * STRING_GAP

      sig { params(left: Numeric, right: Float).void }
      def draw_strings(left, right:)
        Guitar::STRINGS.times do |string|
          y = bottom + string * STRING_GAP
          @pen.line(from: [left, y], to: [right, y], width: STRING_LINE, color: GRAY)
        end

        %w[B A T].each_with_index do |letter, index|
          @pen.text(
            letter,
            x: MARGIN,
            y: bottom + STRING_GAP / 2 + index * (FACTS_SIZE + 1),
            size: FACTS_SIZE,
            style: :bold
          )
        end
      end

      sig { params(x: Float, width: Float).void }
      def bar_line(x, width: BAR_LINE) = @pen.line(from: [x, bottom], to: [x, @y], width:)

      sig { params(x: Float).void }
      def final_bar_line(x)
        bar_line(x - FINAL_GAP)
        bar_line(x, width: FINAL_LINE)
      end

      # --- above the strings -------------------------------------------------------

      # What goes in the row next to the strings, and in the one above that: where the left hand is, and
      # everything that says how to play. Dynamics stay below if there is room for all of a line's.
      sig do
        params(placed: T::Array[[Box, Float]], scale: Float).returns([T::Array[Word], T::Array[Word]])
      end
      def words_above(placed, scale:)
        hands = placed.flat_map { |box, left| hands_in(box, left:, scale:) }
        dynamics = placed.flat_map { |box, left| dynamics_in(box, left:, scale:) }
        tempos = placed.flat_map { |box, left| tempos_in(box, left:, scale:) }
        near = [*hands, *dynamics].sort_by(&:x)
        return [near, spread(tempos)] if apart?(near)

        [hands, spread([*tempos, *dynamics].sort_by.with_index { |word, index| [word.x, index] })]
      end

      # Whether no word runs into the next.
      sig { params(words: T::Array[Word]).returns(T::Boolean) }
      def apart?(words) = words.each_cons(2).all? { |one, other|
        T.must(one).x + width_of(T.must(one)) < T.must(other).x
      }

      # Moves each word past the end of the one before it.
      sig { params(words: T::Array[Word]).returns(T::Array[Word]) }
      def spread(words)
        free = 0.0
        words.map do |word|
          word = word.with(x: free) if word.x < free
          free = word.x + width_of(word) + WORD_GAP
          word
        end
      end

      sig { params(word: Word).returns(Float) }
      def width_of(word)
        width = @pen.width_of(word.said, size: word.size, style: word.style)
        word.bpm ? width + Pen::NOTE_WIDTH : width
      end

      sig { params(word: Word, y: Float).void }
      def draw_word(word, y:)
        x = word.x
        if word.bpm
          @pen.quarter_note(x, y:)
          x += Pen::NOTE_WIDTH
        end

        @pen.text(word.said, x:, y:, size: word.size, style: word.style)
      end

      sig { params(box: Box, left: Float, scale: Float).returns(T::Array[Word]) }
      def hands_in(box, left:, scale:)
        box.onsets.filter_map do |onset|
          mark = @hands[onset.tick] or next
          Word.new(said: mark.label, x: left + onset.x * scale - BEFORE_NOTE, size: SMALL_SIZE)
        end
      end

      sig { params(box: Box, left: Float, scale: Float).returns(T::Array[Word]) }
      def dynamics_in(box, left:, scale:)
        @tab.markings.cues.filter_map do |cue|
          said = cue.dynamic
          next unless said && box.measure.include?(cue.tick)

          x = left + box.note_x(cue.tick) * scale - BEFORE_NOTE
          Word.new(said:, x:, size: FACTS_SIZE, style: :bold_italic)
        end
      end

      # Words, and then a quarter note with its number.
      sig { params(box: Box, left: Float, scale: Float).returns(T::Array[Word]) }
      def tempos_in(box, left:, scale:)
        words = @tab.markings.cues.select(&:words).group_by(&:tick)
        ticks = (words.keys | @tempos.keys).select { |tick| box.measure.include?(tick) }
        ticks.sort.flat_map do |tick|
          x = left + box.note_x(tick) * scale - BEFORE_NOTE
          said = Lettering.printable(words.fetch(tick, []).map(&:words).join(", "))
          bpm = @tempos[tick]
          [
            (Word.new(said:, x:, size: FACTS_SIZE, style: :bold) unless said.empty?),
            (Word.new(said: "= #{bpm}", x:, size: FACTS_SIZE, bpm:) if bpm)
          ].compact
        end
      end

      # --- a measure ---------------------------------------------------------------

      sig { params(box: Box, left: Float, scale: Float).void }
      def draw_box(box, left:, scale:)
        draw_number(box.measure, left:)
        draw_meter(box.measure, left:)
        draw_holds(box, left:, scale:)
        box.onsets.each { |onset| draw_frets(onset, x: left + onset.x * scale) }
        draw_plucking(box, left:, scale:)
        draw_rests(box, left:, scale:)
        draw_beats(box, left:, scale:)
      end

      # The stems, with beams inside each beat.
      sig { params(box: Box, left: Float, scale: Float).void }
      def draw_beats(box, left:, scale:)
        beats = box.onsets.group_by { |onset| (onset.tick - box.measure.start) / beat_of(box.measure) }
        beats.each_value do |beat|
          draw_rhythm(
            beat.map { |onset|
              Stem.new(x: left + onset.x * scale, value: NoteValue.nearest(sounding(onset, box:)))
            }
          )
        end
      end

      # Over the barline, where no note is.
      sig { params(measure: Songs::Measure, left: Float).void }
      def draw_number(measure, left:)
        return unless measure.number.positive?

        @pen.text(measure.number.to_s, x: left, y: @y + SMALL_SIZE - 1, size: NUMBER_SIZE, centered: true)
      end

      # Two numbers, one in each half of the strings.
      sig { params(measure: Songs::Measure, left: Float).void }
      def draw_meter(measure, left:)
        meter = @meters[measure.start] or return
        x = left + METER_ROOM / 2 + 1
        quarter = (@y - bottom) / 4
        @pen.label(meter.first.to_s, x:, y: @y - quarter, size: METER_SIZE)
        @pen.label(meter.last.to_s, x:, y: bottom + quarter, size: METER_SIZE)
      end

      # A line along the string for as long as a note of the tune is held.
      sig { params(box: Box, left: Float, scale: Float).void }
      def draw_holds(box, left:, scale:)
        measure = box.measure
        @holding.holds.each do |hold|
          next unless hold.start < measure.stop && hold.stop > measure.start

          from = measure.include?(hold.start) ? box.x_at(hold.start) * scale + HOLD_GAP : 0
          to = hold.stop < measure.stop ? box.x_at(hold.stop) * scale - HOLD_GAP : box.width * scale
          y = bottom + hold.string * STRING_GAP
          @pen.line(from: [left + from, y], to: [left + to, y], width: HOLD_LINE) if to > from
        end
      end

      # The length that beams stay inside: three eighths in 6/8 and the like.
      sig { params(measure: Songs::Measure).returns(Integer) }
      def beat_of(measure)
        compound = EIGHTHS_IN_COMPOUND_BEAT * EIGHTH
        if measure.beat_type == Scores::Bar::COMPOUND_BEAT_TYPE && (measure.length % compound).zero?
          compound
        else
          BEAT
        end
      end

      sig { params(onset: Onset, x: Float).void }
      def draw_frets(onset, x:)
        fingers = @hands[onset.tick]&.fingers || {}
        onset.places.each do |place|
          said = @tab.fret_label(place, tick: onset.tick)
          y = bottom + place[1] * STRING_GAP
          @pen.label(said, x:, y:, size: FRET_SIZE)
          finger = fingers[place[1]]
          next if finger.nil? || @tab.harmonic?(place, tick: onset.tick)

          beside = x - (@pen.width_of(said, size: FRET_SIZE, style: :bold) + FINGER_ROOM) / 2
          @pen.label(finger.to_s, x: beside, y:, size: FINGER_SIZE, style: :normal)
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
          letters = plucking(onset.tick, onset.places)
          x = left + onset.x * scale
          @pen.text(letters, x:, y: bottom - PLUCKING_ROW - 4, size: PLUCKING_SIZE, centered: true)
        end
      end

      # --- the rhythm --------------------------------------------------------------

      # Until the next onset, or until there is silence.
      sig { params(onset: Onset, box: Box).returns(Integer) }
      def sounding(onset, box:)
        silence = box.rests.find { |start, _| start > onset.tick && start < onset.tick + onset.length }
        silence ? silence.first - onset.tick : onset.length
      end

      # In the row of the stems. A measure without a sound has one in its middle, whatever its length.
      sig { params(box: Box, left: Float, scale: Float).void }
      def draw_rests(box, left:, scale:)
        y = (stem_foot + 2).to_f
        box.rests.each do |start, stop|
          if stop - start == box.measure.length
            @pen.rest(T.must(NoteValue::BINARY.first), x: left + (box.lead + box.width) / 2 * scale, y:)
            next
          end

          values = NoteValue.split(start, stop, grids: @tab.grids)
          # Too short to be seen between the notes around it.
          next if (box.x_at(stop) - box.x_at(start)) * scale < REST_ROOM * values.size

          values.each do |value|
            @pen.rest(value, x: left + box.x_at(start + value.length / 2) * scale, y:)
            start += value.length
          end
        end
      end

      sig { returns(Float) }
      def stem_foot = bottom - STEM_START - PLUCKING_ROW - STEM_LENGTH

      # Stems hang below the strings, joined by beams inside a beat.
      sig { params(stems: T::Array[Stem]).void }
      def draw_rhythm(stems)
        foot = stem_foot
        stems.each_with_index do |stem, index|
          value = stem.value
          next if value.name == "whole"

          top = foot + STEM_LENGTH - (value.name == "half" ? HALF_NOTE_CUT : 0)
          @pen.line(from: [stem.x, top], to: [stem.x, foot], width: STEM)
          @pen.text(".", x: stem.x + 2, y: foot + 1, size: DOT_SIZE, style: :bold) if value.dotted
          (1..value.flags).each { |level|
            draw_beam(stems, index:, level:, y: foot + (level - 1) * BEAM_GAP)
          }
        end

        return if stems.none? { |stem| stem.value.triplet }

        middle = (T.must(stems.first).x + T.must(stems.last).x) / 2
        @pen.text("3", x: middle, y: foot - SMALL_SIZE, size: SMALL_SIZE, centered: true)
      end

      # Joins a stem to the next one. A stem with no neighbor at this level gets a stub.
      sig { params(stems: T::Array[Stem], index: Integer, level: Integer, y: Float).void }
      def draw_beam(stems, index:, level:, y:)
        x = T.must(stems[index]).x
        following = stems[index + 1]
        previous = stems[index - 1] if index.positive?
        if following && following.value.flags >= level
          @pen.line(from: [x, y], to: [following.x, y], width: BEAM)
        elsif previous.nil? || previous.value.flags < level
          @pen.line(from: [x, y], to: [previous ? x - STUB : x + STUB, y], width: BEAM)
        end
      end
    end
  end
end
