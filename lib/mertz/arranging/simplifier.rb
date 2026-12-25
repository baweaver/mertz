# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    # Brings a tab under a ceiling by leaving notes out, the least missed first. It only
    # touches the measures that are too hard, so the rest stay as full as they were.
    class Simplifier
      extend T::Sig

      # A note of the tab, with the part it plays.
      class Part < T::Struct
        const :start, Integer
        const :stop, Integer
        const :pitch, Integer
        const :role, Symbol
      end

      # How much harder than the whole piece a passage may be. In pieces that exam boards
      # grade, the hardest three measures are often more than twice as hard as the rest.
      PASSAGE = 2.5
      EASIEST_PASSAGE = 5.0
      PASSAGE_MEASURES = 3

      # What each step sheds, and all of those before it.
      DOUBLINGS = 1
      CROWDED = 2
      INNER_OFF_BEAT = 3
      INNER = 4
      BASS_OFF_BEAT = 5
      WEAK_BASS = 6
      BASS_AFTER_FIRST = 7
      QUICK_TUNE = 8

      # The tune comes down an octave if it needs the hand to leave the lowest frets.
      HIGH_TUNE = 9
      LAST = HIGH_TUNE

      # Frets on the first string that need no shift from the lowest positions.
      LOW_FRETS = 5

      # How far up the neck a ceiling lets a piece go. Exam boards hardly ever ask a beginner
      # to leave the first position.
      FRETS_PER_LEVEL = 2
      FIRST_FRETS = 1

      # A passage that is this many times too hard skips a step.
      FAR_OVER = 1.5

      # The share of the passages to ease when only the whole is too hard.
      HARDEST_SHARE = 0.34

      # G3. Anything lower at the bottom of a chord is a bass.
      BASS_BELOW = 55

      # Semitones that make a chord what it is, counted from the bass: thirds and sevenths.
      TELLING = T.let([3, 4, 10, 11].freeze, T::Array[Integer])

      # Semitones between the tune and what lies under it.
      CLEARANCE = 2

      # How far the whole tune has to stay from the lowest string to go down an octave.
      ROOM_BELOW = 5

      # Slower tempos to suggest when notes alone don't get there, from the fastest.
      SLOWER = T.let([0.9, 0.8, 0.7, 0.6, 0.5].freeze, T::Array[Float])

      # A sixteenth note, or a note of a triplet, is quick.
      HALF_BEAT = T.let(BEAT / 2, Integer)

      # ceiling is on the scale of Grade#level, from 1 to 10.
      sig { params(tab: Tab, ceiling: Numeric).void }
      def initialize(tab, ceiling:)
        @tab = tab
        @ceiling = T.let(ceiling.to_f, Float)
        @lead = T.let(tab.markings.lead.empty? ? tops : tab.markings.lead, T::Hash[Integer, Integer])
        @levels = T.let({}, T::Hash[Measure, Integer])
      end

      # The first version under the ceiling, or the easiest there is.
      sig { returns(Tab) }
      def call
        return @tab if under?(@tab)

        best = shed(down: 0)
        return best if under?(best) || !room_below?

        lower = shed(down: OCTAVE)
        lower.grade.strain < best.grade.strain ? lower : best
      end

      # Whether the whole and every passage are easy enough.
      sig { params(tab: Tab, clock: Clock).returns(T::Boolean) }
      def under?(tab, clock: tab.clock)
        whole = Grade.for(tab.steps, clock:).strain
        whole.round <= @ceiling && passages(tab, clock:).none? { |_, strain| strain > allowed }
      end

      # The numbers of the measures that are still too hard.
      sig { params(tab: Tab).returns(T::Array[Integer]) }
      def stubborn(tab)
        passages(tab)
          .select { |_, strain| strain > allowed }
          .flat_map { |measures, _| measures.map(&:number) }
          .uniq
      end

      # The share of its tempo at which a tab would be easy enough, if there is one.
      sig { params(tab: Tab).returns(T.nilable(Float)) }
      def tempo_for(tab)
        SLOWER.find do |share|
          slow = tab.clock.tempos.map { |tick, bpm| [tick, bpm * share] }
          under?(tab, clock: Clock.new(slow))
        end
      end

      private

      sig { returns(Integer) }
      def highest_fret = (FRETS_PER_LEVEL * @ceiling + FIRST_FRETS).round

      sig { returns(Float) }
      def allowed = [PASSAGE * @ceiling, EASIEST_PASSAGE].max

      # Sheds a step at a time until the tab is easy enough or there is nothing left to shed.
      sig { params(down: Integer).returns(Tab) }
      def shed(down:)
        @levels.clear
        best = T.let(nil, T.nilable(Tab))
        loop do
          tab = solve(down:)
          best = tab if best.nil? || tab.grade.strain < best.grade.strain
          return give_back(tab, down:) if under?(tab)
          return relieved(best, last: tab, down:) unless ease(tab)
        end
      end

      # Where nothing helped, the bass comes back: a passage that stays hard may as well sound
      # like something.
      sig { params(best: Tab, last: Tab, down: Integer).returns(Tab) }
      def relieved(best, last:, down:)
        stubborn = passages(last).select { |_, strain| strain > allowed }.flat_map(&:first).uniq
        stubborn.each { |measure| @levels[measure] = [level_of(measure), INNER].min }
        fuller = solve(down:)
        worth_it = fuller.grade.strain <= [@ceiling, best.grade.strain].max
        worth_it ? fuller : best
      end

      # Undoes a step everywhere, for as long as the tab stays easy enough.
      sig { params(tab: Tab, down: Integer).returns(Tab) }
      def give_back(tab, down:)
        while @levels.any?
          before = @levels.dup
          @levels.transform_values! { |level| level - 1 }
          @levels.reject! { |_, level| level.zero? }
          fuller = solve(down:)
          if !under?(fuller)
            @levels.replace(before)
            break
          end

          tab = fuller
        end

        tab
      end

      # Moves the hardest measures on by a step. False if they have all been through.
      sig { params(tab: Tab).returns(T::Boolean) }
      def ease(tab)
        found = passages(tab)
        over = found.select { |_, strain| strain > allowed }
        over = hardest(found) if over.empty?
        steps = Hash.new(0)
        over.each do |measures, strain|
          step = strain > FAR_OVER * allowed ? 2 : 1
          measures.each { |measure| steps[measure] = [steps[measure], step].max }
        end

        steps.reject! { |measure, _| level_of(measure) >= LAST }
        steps.each { |measure, step| @levels[measure] = [level_of(measure) + step, LAST].min }
        steps.any?
      end

      sig { params(measure: Measure).returns(Integer) }
      def level_of(measure) = @levels.fetch(measure, 0)

      # The passages to work on when it is only the whole that is too hard.
      sig do
        params(found: T::Array[[T::Array[Measure], Float]])
          .returns(T::Array[[T::Array[Measure], Float]])
      end
      def hardest(found)
        open = found.select { |measures, _| measures.any? { |measure| level_of(measure) < LAST } }
        open.max_by((HARDEST_SHARE * found.size).ceil) { |_, strain| strain }
      end

      # Every few measures in a row, with how hard they are.
      sig { params(tab: Tab, clock: Clock).returns(T::Array[[T::Array[Measure], Float]]) }
      def passages(tab, clock: tab.clock)
        steps = tab.steps.group_by { |step| measure_of(step.tick) }
        size = [PASSAGE_MEASURES, @tab.measures.size].min
        @tab.measures.each_cons(size).filter_map do |measures|
          inside = measures.flat_map { |measure| steps.fetch(measure, []) }
          [measures, Grade.for(inside, clock:).strain] if inside.any?
        end
      end

      sig { params(tick: Integer).returns(Measure) }
      def measure_of(tick)
        T.must(@tab.measures.bsearch { |measure| measure.stop > tick } || @tab.measures.last)
      end

      # Fingers what is left.
      sig { params(down: Integer).returns(Tab) }
      def solve(down:)
        kept = parts.flat_map { |tick, notes| beneath(keep(notes, tick:), down:) }
        spans = kept.map { |note| [note.start, note.stop, note.pitch] }
        spans = spans.uniq { |start, _, pitch| [start, pitch] }.sort
        lead = kept.select { |note| note.role == :tune }.to_h { |note| [note.start, note.pitch] }
        converter(spans).tab(
          tuning: @tab.result.tuning,
          constraints: Constraints.new(held: lead.to_set, tune: lead.to_set),
          markings: marked(lead),
          shed: total - spans.size
        )
      end

      # The tune down by some semitones, with nothing above it: what would bury it comes down
      # by octaves too, or goes.
      sig { params(notes: T::Array[Part], down: Integer).returns(T::Array[Part]) }
      def beneath(notes, down:)
        tune, others = notes.partition { |note| note.role == :tune }
        return notes if tune.empty?

        tune = tune.map { |note| note.with(pitch: note.pitch - down) }
        ceiling = T.must(tune.first).pitch - CLEARANCE
        others = others.map { |note|
          over = [note.pitch - ceiling, 0].max
          note.with(pitch: note.pitch - over.fdiv(OCTAVE).ceil * OCTAVE)
        }
        [*tune, *others.select { |note| note.pitch >= T.must(@tab.tuning.first) }]
      end

      # The markings of the tab, with what is left of the tune.
      sig { params(lead: T::Hash[Integer, Integer]).returns(Markings) }
      def marked(lead)
        before = @tab.markings
        Markings.new(
          lead: before.lead.empty? ? {} : lead,
          cues: before.cues,
          harmonics: before.harmonics
        )
      end

      sig { params(spans: T::Array[Span]).returns(Converter) }
      def converter(spans)
        opening = T.must(@tab.measures.first)
        Converter.new(
          @tab.song(spans),
          title: @tab.title,
          capo: @tab.result.capo,
          hand: Hand.yardstick,
          pickup: opening.number.zero? ? opening.length.fdiv(BEAT) : 0,
          octaves: false
        )
      end

      sig { returns(Integer) }
      def total = parts.values.sum(&:size)

      # --- roles -------------------------------------------------------------------

      # Tick => what is struck there.
      sig { returns(T::Hash[Integer, T::Array[Part]]) }
      def parts
        @parts ||= T.let(
          @tab.steps.to_h { |step| [step.tick, parts_of(step)] },
          T.nilable(T::Hash[Integer, T::Array[Part]])
        )
      end

      sig { params(step: Step).returns(T::Array[Part]) }
      def parts_of(step)
        tune = @lead[step.tick]
        low = step.ends.keys.min
        step.ends.map do |pitch, stop|
          role = if pitch == tune
            :tune
          elsif pitch == low && pitch < BASS_BELOW
            :bass
          else
            :inner
          end

          Part.new(start: step.tick, stop:, pitch:, role:)
        end
      end

      # When nobody says where the tune is: the highest note on each beat.
      sig { returns(T::Hash[Integer, Integer]) }
      def tops
        beats = @tab.steps.group_by { |step| step.tick / BEAT }
        beats.values.to_h do |steps|
          step = T.must(steps.max_by { |candidate| T.must(candidate.ends.keys.max) })
          [step.tick, T.must(step.ends.keys.max)]
        end
      end

      sig { returns(T::Boolean) }
      def room_below? = T.must(@lead.values.min) - OCTAVE >= T.must(@tab.tuning.first) + ROOM_BELOW

      # --- shedding ----------------------------------------------------------------

      # What stays of one moment.
      sig { params(notes: T::Array[Part], tick: Integer).returns(T::Array[Part]) }
      def keep(notes, tick:)
        measure = measure_of(tick)
        level = level_of(measure)
        into = tick - measure.start
        tune = notes.select { |note| note.role == :tune }
        bass = notes.select { |note| note.role == :bass }
        tune = lowered(tune, measure:, above: level >= HIGH_TUNE ? LOW_FRETS : highest_fret)
        tune = [] if level >= QUICK_TUNE && !(into % HALF_BEAT).zero? && short?(tune)
        [
          *tune,
          *keep_bass(bass, tune:, level:, into:, measure:),
          *keep_inner(notes.select { |note| note.role == :inner }, around: tune + bass, level:, into:)
        ]
      end

      # The tune of a measure that goes higher than this many frets comes down an octave, if
      # there is room. It moves as one, so that its shape stays.
      sig { params(notes: T::Array[Part], measure: Measure, above: Integer).returns(T::Array[Part]) }
      def lowered(notes, measure:, above:)
        sung = @lead.filter_map { |tick, pitch| pitch if measure.include?(tick) }
        low, high = sung.minmax
        return notes unless low && high
        return notes if high <= T.must(@tab.tuning.last) + above
        return notes if low - OCTAVE < T.must(@tab.tuning.first)

        notes.map { |note| note.with(pitch: note.pitch - OCTAVE) }
      end

      sig { params(notes: T::Array[Part]).returns(T::Boolean) }
      def short?(notes) = notes.all? { |note| note.stop - note.start < HALF_BEAT }

      sig do
        params(notes: T::Array[Part], around: T::Array[Part], level: Integer, into: Integer)
          .returns(T::Array[Part])
      end
      def keep_inner(notes, around:, level:, into:)
        return [] if level >= INNER || (level >= INNER_OFF_BEAT && !(into % BEAT).zero?)

        names = around.map { |note| note.pitch % OCTAVE }
        notes = notes.reject { |note| names.include?(note.pitch % OCTAVE) } if level >= DOUBLINGS
        level >= CROWDED ? most_telling(notes, bass: around.map(&:pitch).min) : notes
      end

      # The third or the seventh if there is one, or else the highest.
      sig { params(notes: T::Array[Part], bass: T.nilable(Integer)).returns(T::Array[Part]) }
      def most_telling(notes, bass:)
        notes.max_by(1) { |note|
          telling = bass && TELLING.include?((note.pitch - bass) % OCTAVE)
          [telling ? 1 : 0, note.pitch]
        }
      end

      sig do
        params(
          notes: T::Array[Part],
          tune: T::Array[Part],
          level: Integer,
          into: Integer,
          measure: Measure
        )
          .returns(T::Array[Part])
      end
      def keep_bass(notes, tune:, level:, into:, measure:)
        return notes if level < BASS_OFF_BEAT
        return [] unless (into % BEAT).zero?
        return [] if level >= WEAK_BASS && !strong?(into, measure:)
        return [] if level >= BASS_AFTER_FIRST && into.positive?

        notes.map { |note| on_open_string(note, tune:) }
      end

      # The first beat, and the middle one if there is one.
      sig { params(into: Integer, measure: Measure).returns(T::Boolean) }
      def strong?(into, measure:) = into.zero? || into * 2 == measure.length

      # The same note on an open bass string, if one has it.
      sig { params(note: Part, tune: T::Array[Part]).returns(Part) }
      def on_open_string(note, tune:)
        open = @tab.tuning.first(Hand::BASS_STRINGS).find { |string|
          ((string - note.pitch) % OCTAVE).zero? && tune.all? { |sung| sung.pitch > string }
        }
        open ? note.with(pitch: open) : note
      end
    end
  end
end
