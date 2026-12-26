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

      # The same for a single measure. A short burst may be harder than a passage.
      BURST = 5.0
      EASIEST_BURST = 10.0

      # A tab is under a ceiling if it would be rounded to it.
      HALF_LEVEL = 0.5

      # What each step sheds, and all of those before it. A voice between the tune and the bass thins out
      # with the bass.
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

      # From this ceiling on, a phrase may go as high as Height allows. Below it, the limit is
      # for a beginner.
      FREE = 3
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

      # The most notes in a chord, up to each ceiling.
      MOST_NOTES = T.let({2.0 => 3, 5.0 => 4, 10.0 => 5}.freeze, T::Hash[Float, Integer])

      # The fewest semitones between two notes of a chord. Low down they need more room, or
      # they turn to mud.
      CLOSEST = 3
      CLOSEST_LOW = 5
      LOW = 53

      # How many fingers may land together after a jump, up to each ceiling.
      LANDING = T.let({2.0 => 1, 4.0 => 2, 7.0 => 3, 10.0 => 4}.freeze, T::Hash[Float, Integer])

      # A jump goes at least this many frets, in less than this many seconds.
      JUMP = 2
      TIME_TO_LAND = 1.0

      # Passages that use less than this share of what they may get notes back, and how often
      # to try.
      SPARE = 0.7
      REFILLS = 3

      # How often to look for jumps again, since a new fingering has new ones.
      LOOKS = 4

      # Semitones between the tune and what lies under it.
      CLEARANCE = 2

      # How far the whole tune has to stay from the lowest string to go down an octave.
      ROOM_BELOW = 5

      # Slower tempos to suggest when notes alone don't get there, from the fastest.
      SLOWER = T.let([0.9, 0.8, 0.7, 0.6, 0.5].freeze, T::Array[Float])

      # A sixteenth note, or a note of a triplet, is quick.
      HALF_BEAT = T.let(BEAT / 2, Integer)

      # How many levels harder the passages that matter most may be.
      STRETCH = 3

      # ceiling is on the scale of Grade#level, from 1 to 10. highlights are the numbers of
      # measures that may be harder. With keep_height the tune stays in the octave it is in, for
      # when it was put there on purpose.
      sig do
        params(tab: Tab, ceiling: Numeric, highlights: T::Array[T::Range[Integer]], keep_height: T::Boolean)
          .void
      end
      def initialize(tab, ceiling:, highlights: [], keep_height: false)
        @tab = tab
        @keep_height = keep_height
        @ceiling = T.let(ceiling.to_f, Float)
        @highlights = T.let(highlights, T::Array[T::Range[Integer]])
        @drones = T.let(Drones.of(tab), T::Set[Strike])
        @lines = T.let(tab.markings.lines - @drones, T::Set[Strike])
        @lead = T.let(tab.markings.lead.empty? ? tops : tab.markings.lead, T::Hash[Integer, Integer])
        @height = T.let(Height.new(tab, lead: @lead), Height)
        @levels = T.let({}, T::Hash[Measure, Integer])

        # Where the hand lands after a jump, and needs a lighter chord.
        @landings = T.let(Set.new, T::Set[Integer])
      end

      # The first version under the ceiling, or the easiest there is.
      sig { returns(Tab) }
      def call
        return @tab if airy? && landings(@tab).empty? && under?(@tab)

        best = shed(down: 0)
        return best if under?(best) || !room_below?

        lower = shed(down: OCTAVE)
        strain(lower) < strain(best) ? lower : best
      end

      # Whether the whole and every passage are easy enough.
      sig { params(tab: Tab, clock: Clock).returns(T::Boolean) }
      def under?(tab, clock: tab.clock)
        strain(tab, clock:) < @ceiling + HALF_LEVEL && passages(tab, clock:).none? { |_, load| load > 1 }
      end

      # How hard a tab is, apart from the passages that may be harder.
      sig { params(tab: Tab, clock: Clock).returns(Float) }
      def strain(tab, clock: tab.clock)
        rest = tab.steps.reject { |step| highlight_at(measure_of(step.tick)) }
        rest.empty? ? 0.0 : Grade.for(rest, clock:).strain
      end

      # The numbers of the measures that are still too hard.
      sig { params(tab: Tab).returns(T::Array[Integer]) }
      def stubborn(tab) = too_hard(tab).map(&:number)

      # Whether a phrase goes higher than the ceiling allows, and could come down.
      sig { returns(T::Boolean) }
      def high?
        return false if @keep_height

        @height.phrases.any? { |phrase| @height.comes_down?(phrase, limit: frets_for(phrase)) }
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

      sig { params(measure: Measure).returns(T.nilable(T::Range[Integer])) }
      def highlight_at(measure) = @highlights.find { |numbers| numbers.cover?(measure.number) }

      sig { params(measure: Measure).returns(Float) }
      def ceiling_of(measure) = highlight_at(measure) ? stretched : @ceiling

      sig { returns(Float) }
      def stretched = [@ceiling + STRETCH, Grade::LEVELS.end.to_f].min

      sig { params(ceiling: Float).returns(Integer) }
      def highest_fret(ceiling)
        ceiling < FREE ? (FRETS_PER_LEVEL * ceiling + FIRST_FRETS).round : Height::FREE_FRETS
      end

      # The measures of every passage that is too hard.
      sig { params(tab: Tab).returns(T::Array[Measure]) }
      def too_hard(tab) = passages(tab).select { |_, load| load > 1 }.flat_map(&:first).uniq

      # Sheds a step at a time until the tab is easy enough or there is nothing left to shed.
      sig { params(down: Integer).returns(Tab) }
      def shed(down:)
        @levels.clear
        @landings.clear
        best = T.let(nil, T.nilable(Tab))
        loop do
          tab = lighten(solve(down:), down:)
          best = tab if best.nil? || strain(tab) < strain(best)
          return refill(give_back(tab, down:), down:) if under?(tab)
          return relieved(best, last: tab, down:) unless ease(tab)
        end
      end

      # Takes weight off the chords that the hand has to jump to, until none is too heavy.
      sig { params(tab: Tab, down: Integer).returns(Tab) }
      def lighten(tab, down:)
        LOOKS.times do
          found = landings(tab).reject { |tick| @landings.include?(tick) }
          break if found.empty?

          @landings.merge(found)
          tab = solve(down:)
        end

        tab
      end

      # Where too many fingers land together after a jump. An open string on the way gives
      # the hand time to move.
      sig { params(tab: Tab).returns(T::Array[Integer]) }
      def landings(tab)
        hand = T.let(nil, T.nilable(Integer))
        before = T.let(nil, T.nilable(Step))
        tab
          .steps
          .select do |step|
            from = hand
            hand, = Hand.yardstick.move(hand, shape: step.shape)
            frets = from && hand ? (hand - from).abs : 0
            heavy = heavy?(step, after: before, frets:, clock: tab.clock)
            before = step
            heavy
          end
          .map(&:tick)
      end

      sig { params(step: Step, after: T.nilable(Step), frets: Integer, clock: Clock).returns(T::Boolean) }
      def heavy?(step, after:, frets:, clock:)
        return false if frets < JUMP || after.nil? || after.shape.hand.nil?

        most = up_to(LANDING, measure: measure_of(step.tick))
        time = clock.seconds_at(step.tick) - clock.seconds_at(after.tick)
        step.shape.fingers.values.uniq.size > most && time < TIME_TO_LAND
      end

      # What a table allows under the ceiling of a measure.
      sig { params(table: T::Hash[Float, Integer], measure: Measure).returns(Integer) }
      def up_to(table, measure:)
        ceiling = ceiling_of(measure)
        T.must(table.find { |most, _| ceiling <= most }).last
      end

      # Where nothing helped, the bass comes back: a passage that stays hard may as well sound
      # like something.
      sig { params(best: Tab, last: Tab, down: Integer).returns(Tab) }
      def relieved(best, last:, down:)
        too_hard(last).each { |measure| @levels[measure] = [level_of(measure), INNER].min }
        fuller = solve(down:)
        worth_it = strain(fuller) <= [@ceiling, strain(best)].max
        worth_it ? fuller : best
      end

      # Undoes a step everywhere, for as long as the tab stays easy enough.
      sig { params(tab: Tab, down: Integer).returns(Tab) }
      def give_back(tab, down:)
        while @levels.any?
          before = @levels.dup
          @levels.transform_values! { |level| level - 1 }
          @levels.reject! { |_, level| level.zero? }
          fuller = lighten(solve(down:), down:)
          if !under?(fuller)
            @levels.replace(before)
            break
          end

          tab = fuller
        end

        tab
      end

      # Undoes a step where a passage is easier than it has to be, so that thinning one place
      # doesn't leave its neighbors bare.
      sig { params(tab: Tab, down: Integer).returns(Tab) }
      def refill(tab, down:)
        REFILLS.times do
          before = @levels.dup
          bare = passages(tab).select { |_, load| load < SPARE }.flat_map(&:first).uniq
          bare &= @levels.keys
          break if bare.empty?

          bare.each { |measure| @levels[measure] = level_of(measure) - 1 }
          @levels.reject! { |_, level| level.zero? }
          fuller = lighten(solve(down:), down:)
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
        over = found.select { |_, load| load > 1 }
        over = hardest(found) if over.empty?
        steps = Hash.new(0)
        over.each do |measures, load|
          step = load > FAR_OVER ? 2 : 1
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
        open = found.select { |measures, _|
          measures.any? { |measure| level_of(measure) < LAST && !highlight_at(measure) }
        }
        open.max_by((HARDEST_SHARE * found.size).ceil) { |_, load| load }
      end

      # Every few measures in a row, with how hard they are as a share of how hard they may
      # be. A highlight is one more of those, and has to fit its own ceiling as a whole.
      sig { params(tab: Tab, clock: Clock).returns(T::Array[[T::Array[Measure], Float]]) }
      def passages(tab, clock: tab.clock)
        steps = tab.steps.group_by { |step| measure_of(step.tick) }
        size = [PASSAGE_MEASURES, @tab.measures.size].min
        marked = @highlights.map { |numbers|
          @tab.measures.select { |measure| numbers.cover?(measure.number) }
        }
        [
          *marked.map { |measures| [measures, stretched] },
          *@tab.measures.each_cons(size).map { |measures| [measures, allowed(measures)] },
          *@tab.measures.map { |measure| [[measure], allowed_burst(measure)] }
        ].filter_map do |measures, most|
          inside = measures.flat_map { |measure| steps.fetch(measure, []) }
          [measures, Grade.for(inside, clock:).strain / most] if inside.any?
        end
      end

      sig { params(measures: T::Array[Measure]).returns(Float) }
      def allowed(measures)
        ceiling = T.must(measures.map { |measure| ceiling_of(measure) }.max)
        Grade.bent([PASSAGE * ceiling, EASIEST_PASSAGE].max)
      end

      sig { params(measure: Measure).returns(Float) }
      def allowed_burst(measure) = Grade.bent([BURST * ceiling_of(measure), EASIEST_BURST].max)

      sig { params(tick: Integer).returns(Measure) }
      def measure_of(tick)
        T.must(@tab.measures.bsearch { |measure| measure.stop > tick } || @tab.measures.last)
      end

      # Fingers what is left.
      sig { params(down: Integer).returns(Tab) }
      def solve(down:)
        kept = parts.flat_map { |tick, notes|
          beneath(keep(notes, tick:), down: highlight_at(measure_of(tick)) ? 0 : down)
        }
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
          lines: before.lines,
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
          bass = pitch == low && pitch < BASS_BELOW
          role = pitch == tune ? :tune : bass ? :bass : :inner
          role = :line if role == :inner && @lines.include?([step.tick, pitch])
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
        tune, bass, line, inner = %i[tune bass line inner].map { |role| notes.select { |note| note.role == role } }
        tune = keep_tune(T.must(tune), level:, into:, measure:)
        bass = keep_bass(T.must(bass), tune:, level:, into:, measure:)
        line = [] unless line_stays?(level:, into:, measure:)
        inner = [
          *line,
          *keep_inner(T.must(inner), around: [*tune, *bass, *line], level:, on_beat: measure.on_beat?(tick))
        ]
        kept = [*tune, *bass, *with_room(inner, around: tune + bass, measure:)]
        @landings.include?(tick) ? light(kept, measure:) : kept
      end

      # A chord to land on: the tune, and then what costs no finger or is left of them.
      sig { params(notes: T::Array[Part], measure: Measure).returns(T::Array[Part]) }
      def light(notes, measure:)
        most = up_to(LANDING, measure:)
        open, fretted = notes.partition { |note| @tab.tuning.include?(note.pitch) }
        order = %i[tune bass line inner]
        open + fretted.sort_by { |note| T.must(order.index(note.role)) }.first(most)
      end

      sig do
        params(notes: T::Array[Part], level: Integer, into: Integer, measure: Measure)
          .returns(T::Array[Part])
      end
      def keep_tune(notes, level:, into:, measure:)
        return [] if level >= QUICK_TUNE && !(into % HALF_BEAT).zero? && short?(notes)

        lowered(notes, phrase: @height.phrase_of(measure))
      end

      # A phrase that goes too high comes down an octave, if there is room. It moves as one,
      # so that its shape stays and the tune only changes octave where it breathes.
      sig { params(notes: T::Array[Part], phrase: T::Array[Measure]).returns(T::Array[Part]) }
      def lowered(notes, phrase:)
        return notes if @keep_height || !@height.comes_down?(phrase, limit: frets_for(phrase))

        notes.map { |note| note.with(pitch: note.pitch - OCTAVE) }
      end

      # How high a phrase may go.
      sig { params(phrase: T::Array[Measure]).returns(Integer) }
      def frets_for(phrase)
        return LOW_FRETS if phrase.any? { |measure| level_of(measure) >= HIGH_TUNE }

        highest_fret(T.must(phrase.map { |measure| ceiling_of(measure) }.max))
      end

      sig { params(notes: T::Array[Part]).returns(T::Boolean) }
      def short?(notes) = notes.all? { |note| note.stop - note.start < HALF_BEAT }

      sig do
        params(notes: T::Array[Part], around: T::Array[Part], level: Integer, on_beat: T::Boolean)
          .returns(T::Array[Part])
      end
      def keep_inner(notes, around:, level:, on_beat:)
        return [] if level >= INNER || (level >= INNER_OFF_BEAT && !on_beat)

        names = around.map { |note| note.pitch % OCTAVE }
        if level >= DOUBLINGS
          notes = notes.reject { |note| names.include?(note.pitch % OCTAVE) || drones?(note) }
        end

        level >= CROWDED ? most_telling(notes, bass: around.map(&:pitch).min) : notes
      end

      sig { params(note: Part).returns(T::Boolean) }
      def drones?(note) = @drones.include?([note.start, note.pitch])

      # Whether no chord is crowded as it is, and no phrase is too high.
      sig { returns(T::Boolean) }
      def airy?
        @levels.clear
        parts.all? { |tick, notes| (notes - keep(notes, tick:)).empty? }
      end

      # As many inner notes as there is room for: those of a voice first, then those that tell the most about the chord
      # first, then new names, then the highest.
      sig do
        params(notes: T::Array[Part], around: T::Array[Part], measure: Measure)
          .returns(T::Array[Part])
      end
      def with_room(notes, around:, measure:)
        most = up_to(MOST_NOTES, measure:)
        chosen = T.let([], T::Array[Part])
        ranked(notes, around:).each do |note|
          others = around + chosen
          chosen << note if others.size < most && others.all? { |other| apart?(note, other) }
        end

        chosen
      end

      sig { params(notes: T::Array[Part], around: T::Array[Part]).returns(T::Array[Part]) }
      def ranked(notes, around:)
        bass = around.map(&:pitch).min
        names = around.map { |note| note.pitch % OCTAVE }
        notes.sort_by do |note|
          doubled = names.include?(note.pitch % OCTAVE)
          [note.role == :line ? 0 : 1, telling?(note, bass:) ? 0 : 1, doubled ? 1 : 0, -note.pitch]
        end
      end

      sig { params(one: Part, other: Part).returns(T::Boolean) }
      def apart?(one, other)
        low, high = [one.pitch, other.pitch].minmax
        T.must(high) - T.must(low) >= (T.must(low) < LOW ? CLOSEST_LOW : CLOSEST)
      end

      sig { params(note: Part, bass: T.nilable(Integer)).returns(T::Boolean) }
      def telling?(note, bass:) = !bass.nil? && TELLING.include?((note.pitch - bass) % OCTAVE)

      # The third or the seventh if there is one, or else the highest.
      sig { params(notes: T::Array[Part], bass: T.nilable(Integer)).returns(T::Array[Part]) }
      def most_telling(notes, bass:)
        notes.max_by(1) { |note| [telling?(note, bass:) ? 1 : 0, note.pitch] }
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
        return [] unless (into % measure.beat).zero?
        return [] if level >= WEAK_BASS && !strong?(into, measure:)
        return [] if level >= BASS_AFTER_FIRST && into.positive?

        notes.map { |note| on_open_string(note, tune:) }
      end

      # Notes of a voice between the tune and the bass: on the beats, then on the strong ones, then on the
      # first.
      sig { params(level: Integer, into: Integer, measure: Measure).returns(T::Boolean) }
      def line_stays?(level:, into:, measure:)
        return true if level < BASS_OFF_BEAT
        return (into % measure.beat).zero? if level < WEAK_BASS

        level < BASS_AFTER_FIRST ? strong?(into, measure:) : level < QUICK_TUNE && into.zero?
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
