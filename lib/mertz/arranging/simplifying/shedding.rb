# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Simplifying
      # What stays of each moment of a tab. Every measure has a level, and with each level it sheds more:
      # first what is missed least.
      class Shedding
        extend T::Sig

        # A note of the tab, with the part it plays.
        class Part
          extend T::Sig

          T::Sig::WithoutRuntime.sig { returns(Integer) }
          attr_reader :start

          T::Sig::WithoutRuntime.sig { returns(Integer) }
          attr_reader :stop

          T::Sig::WithoutRuntime.sig { returns(Integer) }
          attr_reader :pitch

          T::Sig::WithoutRuntime.sig { returns(Symbol) }
          attr_reader :role

          T::Sig::WithoutRuntime.sig { params(start: Integer, stop: Integer, pitch: Integer, role: Symbol).void }
          def initialize(start:, stop:, pitch:, role:)
            @start = start
            @stop = stop
            @pitch = pitch
            @role = role
          end

          # The same note at another pitch.
          T::Sig::WithoutRuntime.sig { params(pitch: Integer).returns(Part) }
          def moved_to(pitch) = Part.new(start:, stop:, pitch:, role:)
        end

        # The tune, the other half of its figure, and what goes on over it, which is heard as well as it is.
        TUNE = T.let(%i[tune figure over].freeze, T::Array[Symbol])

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

        # G3. Anything lower at the bottom of a chord is a bass, and so is whatever a measure begins with there.
        BASS_BELOW = 55

        # Semitones that make a chord what it is, counted from the bass: thirds and sevenths.
        TELLING = T.let([3, 4, 10, 11].freeze, T::Array[Integer])

        THIRDS = T.let([3, 4].freeze, T::Array[Integer])

        # The most notes in a chord, up to each ceiling.
        MOST_NOTES = T.let({2.0 => 3, 5.0 => 4, 10.0 => 5}.freeze, T::Hash[Float, Integer])

        # The most where the accompaniment has another rhythm than the one that was written, so that it stays light.
        LIGHT = 3

        # In ticks: a bass this short only leads to the next one.
        GRACE = 12

        # The fewest semitones between two notes of a chord. Low down they need more room, or they turn to mud, though
        # over a bass from D3 up a third is clear.
        CLOSEST = 3
        CLOSEST_LOW = 5
        LOW = 53
        LOW_BASS = 50

        # Semitones between the tune and what lies under it.
        CLEARANCE = 2

        # How far the whole tune has to stay from the lowest string to go down an octave.
        ROOM_BELOW = 5

        # A sixteenth note, or a note of a triplet, is quick.
        HALF_BEAT = T.let(BEAT / 2, Integer)

        # How much each measure sheds. One that isn't here is whole.
        T::Sig::WithoutRuntime.sig { returns(T::Hash[Songs::Measure, Integer]) }
        attr_reader :levels

        # Where the hand lands after a jump, and needs a lighter chord.
        T::Sig::WithoutRuntime.sig { returns(T::Set[Integer]) }
        attr_reader :landings

        # What a moment loses where the hand is in a hurry: all but the tune, and then the tune too.
        BARE = 1
        SILENT = 2

        # With keep_height the tune stays in the octave it is in. way is for the whole piece, and the levels come on top.
        T::Sig::WithoutRuntime.sig {
          params(
            tab: Tabs::Tab,
            allowance: Allowance,
            keep_height: T::Boolean,
            way: Way
          )
            .void
        }
        def initialize(tab, allowance:, keep_height:, way: Way.new)
          @way = way
          @tab = tab
          @allowance = allowance
          @keep_height = keep_height
          @drones = T.let(Voices::Drones.of(tab), T::Set[Strike])
          @lines = T.let(tab.markings.lines - @drones, T::Set[Strike])
          @lead = T.let(tab.markings.lead.empty? ? tops : tab.markings.lead, T::Hash[Integer, Integer])
          @height = T.let(Height.new(tab, lead: @lead), Height)
          @levels = T.let({}, T::Hash[Songs::Measure, Integer])
          @landings = T.let(Set.new, T::Set[Integer])
          @calmed = T.let({}, T::Hash[Integer, Integer])
          @stray = T.let(Set.new, T::Set[Integer])
          @gait = T.let(gait, Voices::Gait)
          @density = T.let(Density.new(tab), Density)
        end

        # Everything that stays, with the tune down by some semitones where the music isn't a highlight.
        T::Sig::WithoutRuntime.sig { params(down: Integer).returns(T::Array[Part]) }
        def call(down:)
          parts.flat_map { |tick, notes|
            beneath(keep(notes, tick:), down: @allowance.highlight_at(@allowance.measure_of(tick)) ? 0 : down)
          }
        end

        # Whether there are more grips somewhere than there is time for.
        T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
        def dense? = @density.implied.any?

        # Everything but what those grips can do without.
        T::Sig::WithoutRuntime.sig { returns(T::Array[Part]) }
        def sparse = parts.flat_map { |tick, notes| implied?(tick) ? implied(notes, tick:) : notes }

        # Notes before anything went.
        T::Sig::WithoutRuntime.sig { returns(Integer) }
        def total = parts.values.sum(&:size)

        # Back to a tab that is whole.
        T::Sig::WithoutRuntime.sig { void }
        def restore
          @levels.clear
          @landings.clear
          @calmed.clear
          @stray.clear
        end

        T::Sig::WithoutRuntime.sig { params(measure: Songs::Measure).returns(Integer) }
        def level_of(measure) = [@levels.fetch(measure, 0), @way.least].max

        # The same for a moment. What is struck last keeps its top, its bass and its third, so that the piece ends.
        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(Integer) }
        def level_at(tick)
          level = level_of(@allowance.measure_of(tick))
          finish?(tick) ? [level, INNER].min : level
        end

        # Whether less is struck in a measure than it has beats.
        T::Sig::WithoutRuntime.sig { params(measure: Songs::Measure).returns(T::Boolean) }
        def still?(measure)
          parts.keys.count { |tick| tick >= measure.start && tick < measure.stop } < measure.length / measure.beat
        end

        # Takes something from the moments that the hand has no time to get to: what accompanies the tune there, then what
        # accompanies it right before, and in the end the one of the two that is off the beat. False if nothing is left.
        T::Sig::WithoutRuntime.sig { params(ticks: T::Array[Integer]).returns(T::Boolean) }
        def calm(ticks)
          ticks.count { |tick| calmed?(tick) }.positive?
        end

        # Takes out what is left of figures that are mostly gone. left are the moments that something stayed of. False
        # if they are even already, or nobody knows what the tune is.
        T::Sig::WithoutRuntime.sig { params(left: T::Set[Integer]).returns(T::Boolean) }
        def even(left)
          return false if @tab.markings.lead.empty?

          !@stray.merge(found = @gait.stray(left)).nil? && found.any?
        end

        # Whether no chord is crowded as it is, and no phrase is too high.
        T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
        def airy?
          parts.all? { |tick, notes| (notes - keep(notes, tick:)).empty? }
        end

        # Whether a phrase goes higher than the ceiling allows, and could come down.
        T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
        def high?
          return false if @keep_height

          @height.phrases.any? { |phrase| @height.comes_down?(phrase, limit: frets_for(phrase)) }
        end

        T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
        def room_below? = T.must(@lead.values.min) - OCTAVE >= T.must(@tab.tuning.first) + ROOM_BELOW

        private

        T::Sig::WithoutRuntime.sig { returns(Voices::Gait) }
        def gait = Voices::Gait.new(@tab.steps.map(&:tick), tune: @lead.keys.to_set, measures: @tab.measures)

        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(T::Boolean) }
        def calmed?(tick)
          before = parts.keys.select { |other| other < tick && @calmed[other] != SILENT }.max
          both = [tick, before].compact
          bare = both.find { |one| !@calmed.key?(one) && accompanied?(one) }
          return !(@calmed[bare] = BARE).nil? if bare

          weak = both.find { |one| !finish?(one) && !@allowance.measure_of(one).on_beat?(one) } or return false
          @calmed[weak] = SILENT
          true
        end

        # Whether something may accompany the tune there.
        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(T::Boolean) }
        def plays?(tick) = @way.plays?(tick, measure: @allowance.measure_of(tick))

        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(T::Boolean) }
        def finish?(tick) = tick == T.must(@tab.steps.last).tick

        # Whether a finger is needed there for more than the tune.
        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(T::Boolean) }
        def accompanied?(tick) = keep(parts.fetch(tick), tick:).then { |notes| bare(notes).size < notes.size }

        # The tune down by some semitones, with nothing above it: what would bury it comes down
        # by octaves too, or goes. So does what would end up under the bass.
        T::Sig::WithoutRuntime.sig { params(notes: T::Array[Part], down: Integer).returns(T::Array[Part]) }
        def beneath(notes, down:)
          tune, others = notes.partition { |note| TUNE.include?(note.role) }
          return notes if tune.empty?

          tune = tune.map { |note| note.moved_to(note.pitch - down) }
          ceiling = T.must(tune.map(&:pitch).max) - CLEARANCE
          others = others.map { |note|
            over = [note.pitch - ceiling, 0].max
            note.moved_to(note.pitch - over.fdiv(OCTAVE).ceil * OCTAVE)
          }
          floor = others.find { |note| note.role == :bass }&.pitch || T.must(@tab.tuning.first)
          [*tune, *others.select { |note| note.pitch >= floor }]
        end

        # Tick => what is struck there.
        T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, T::Array[Part]]) }
        def parts
          @parts ||= T.let(
            @tab.steps.to_h { |step| [step.tick, parts_of(step)] },
            T.nilable(T::Hash[Integer, T::Array[Part]])
          )
        end

        T::Sig::WithoutRuntime.sig { params(step: Guitar::Step).returns(T::Array[Part]) }
        def parts_of(step)
          low, high = step.ends.keys.minmax
          top = high if high != low && finish?(step.tick) && !@lead.key?(step.tick)
          first = @tab.measure_at(step.tick).start == step.tick
          step.ends.map do |pitch, stop|
            bass = pitch == low && (pitch < BASS_BELOW || first)
            role = pitch == top ? :tune : role_of([step.tick, pitch], bass:)
            Part.new(start: step.tick, stop:, pitch:, role:)
          end
        end

        # bass says whether it is at the bottom, and low.
        T::Sig::WithoutRuntime.sig { params(strike: Strike, bass: T::Boolean).returns(Symbol) }
        def role_of(strike, bass:)
          return :tune if @lead[strike.first] == strike.last

          marked = {over: @tab.markings.over, figure: @tab.markings.figure}
          role, = marked.find { |_, strikes| strikes.include?(strike) }
          role || (bass ? :bass : @lines.include?(strike) ? :line : :inner)
        end

        # When nobody says where the tune is: the highest note on each beat.
        T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, Integer]) }
        def tops
          beats = @tab.steps.group_by { |step| step.tick - @tab.measure_at(step.tick).into_beat(step.tick) }
          beats.values.to_h do |steps|
            step = T.must(steps.max_by { |candidate| T.must(candidate.ends.keys.max) })
            [step.tick, T.must(step.ends.keys.max)]
          end
        end

        # The tune with its figure, the bass, the voices between them, and the rest. Where all that accompanies a tune only
        # plays on the beats, what is over it does too.
        T::Sig::WithoutRuntime.sig { params(notes: T::Array[Part]).returns(T::Array[T::Array[Part]]) }
        def by_role(notes)
          top = @way.running? ? TUNE : TUNE - [:over]
          [top, %i[bass], [:line, *(TUNE - top)], %i[inner]].map { |roles|
            notes.select { |note| roles.include?(note.role) }
          }
        end

        # Off the beat only the tune stays, and a bass that the one on the beat was only leading to.
        T::Sig::WithoutRuntime.sig {
          params(tune: T::Array[Part], bass: T::Array[Part], tick: Integer).returns(T::Array[Part])
        }
        def resolved(tune, bass:, tick:)
          before = (tick - GRACE...tick).filter_map { |at| parts[at] }.flatten.select { |note| note.role == :bass }
          led = tune.any? &&
            before.any? { |note| note.stop <= tick && @allowance.measure_of(note.start).on_beat?(note.start) }
          led ? [*tune, *bass] : tune
        end

        # What stays of one moment.
        T::Sig::WithoutRuntime.sig { params(notes: T::Array[Part], tick: Integer).returns(T::Array[Part]) }
        def keep(notes, tick:)
          return [] if @calmed[tick] == SILENT

          kept = under_tune(kept_at(notes, tick:).then { |some| some.empty? ? pulse(notes, tick:) : some }, tick:)
          return kept.select { |note| TUNE.include?(note.role) } if @stray.include?(tick) && !finish?(tick)

          kept = in_turn(kept, tick:) if @way.apart
          kept = implied(kept, tick:) if implied?(tick)
          @calmed[tick] == BARE ? bare(kept) : kept
        end

        # Between the strong beats either the tune is struck or one note that accompanies it, whichever is there. A chord
        # that only comes after the bass, as in a waltz, leaves the tune the note that tells the most about it.
        T::Sig::WithoutRuntime.sig { params(notes: T::Array[Part], tick: Integer).returns(T::Array[Part]) }
        def in_turn(notes, tick:)
          return notes if finish?(tick) || @allowance.measure_of(tick).on_strong_beat?(tick)

          tune, others = notes.partition { |note| TUNE.include?(note.role) }
          return tune if tune.any? && !harmonies.include?(tick)

          tune + most_telling(others, bass: sounding(tick, roles: %i[bass])&.pitch)
        end

        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(T::Boolean) }
        def implied?(tick) = @density.implied.include?(tick) && !finish?(tick)

        # What says the most about a chord where there is no time for a grip: the tune, the bass that a measure begins with and
        # what costs no finger. Where the tune is silent it is the bass of a beat, or else the note that tells the most.
        T::Sig::WithoutRuntime.sig { params(notes: T::Array[Part], tick: Integer).returns(T::Array[Part]) }
        def implied(notes, tick:)
          measure = @allowance.measure_of(tick)
          open, fretted = notes.partition { |note| @tab.tuning.include?(note.pitch) }
          bass = fretted.select { |note| note.role == :bass }
          staying = fretted.select { |note| TUNE.include?(note.role) } + (measure.start == tick ? bass : [])
          return open + staying if staying.any?
          return open + bass if bass.any? && measure.on_beat?(tick)

          open + most_telling(fretted, bass: sounding(tick - 1, roles: %i[bass])&.pitch)
        end

        # Where a chord is struck for the first time since the last strong beat.
        T::Sig::WithoutRuntime.sig { returns(T::Set[Integer]) }
        def harmonies
          @harmonies ||= T.let(
            begin
              chords = parts.select { |_, notes|
                notes.any? { |note| !TUNE.include?(note.role) && note.role != :bass }
              }
              chords.keys.uniq { |tick| strong_before(tick) }.to_set
            end,
            T.nilable(T::Set[Integer])
          )
        end

        # The last strong beat by then.
        T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(Integer) }
        def strong_before(tick)
          measure = @allowance.measure_of(tick)
          middle = measure.start + measure.length / 2
          measure.on_strong_beat?(middle) && tick >= middle ? middle : measure.start
        end

        # A chord thins out to one note before its moment goes, since a running accompaniment is known by its rhythm. Under
        # a note that the tune only holds it always stays: it is all that moves.
        T::Sig::WithoutRuntime.sig { params(notes: T::Array[Part], tick: Integer).returns(T::Array[Part]) }
        def pulse(notes, tick:)
          return [] unless plays?(tick) || finish?(tick)

          stays = @gait.held?(tick) || level_at(tick) < BASS_OFF_BEAT
          stays && notes.none? { |note| TUNE.include?(note.role) } ? notes.max_by(1, &:pitch) : []
        end

        # Where a phrase came down, what lay under its tune comes down too, or goes if it would lie under the bass.
        T::Sig::WithoutRuntime.sig { params(notes: T::Array[Part], tick: Integer).returns(T::Array[Part]) }
        def under_tune(notes, tick:)
          return notes unless comes_down?(@height.phrase_of(@allowance.measure_of(tick)))

          top = sounding(tick, roles: TUNE)&.then { |note| note.pitch - OCTAVE } or return notes
          ground = sounding(tick, roles: %i[bass])&.pitch || T.must(@tab.tuning.first) - 1
          notes.filter_map do |note|
            next note if TUNE.include?(note.role) || note.pitch < top

            low = note.moved_to(note.pitch - OCTAVE)
            low if low.pitch > ground
          end
        end

        # The last note with one of these roles that was struck by then, in its measure or the one before.
        T::Sig::WithoutRuntime.sig { params(tick: Integer, roles: T::Array[Symbol]).returns(T.nilable(Part)) }
        def sounding(tick, roles:)
          @struck ||= T.let(
            [TUNE, %i[bass]].to_h { |some| [some, parts.values.flatten.select { |note| some.include?(note.role) }] },
            T.nilable(T::Hash[T::Array[Symbol], T::Array[Part]])
          )
          line = @struck.fetch(roles)
          index = line.bsearch_index { |note| note.start > tick } || line.size
          line[index - 1] if index.positive? && tick - line.fetch(index - 1).start < BAR
        end

        # The tune and what costs no finger.
        T::Sig::WithoutRuntime.sig { params(notes: T::Array[Part]).returns(T::Array[Part]) }
        def bare(notes)
          open, fretted = notes.partition { |note| @tab.tuning.include?(note.pitch) }
          tune = notes.find { |note| note.role == :tune } || notes.max_by(&:pitch)
          (open + fretted.select { |note| note == tune }).uniq
        end

        T::Sig::WithoutRuntime.sig { params(notes: T::Array[Part], tick: Integer).returns(T::Array[Part]) }
        def kept_at(notes, tick:)
          measure = @allowance.measure_of(tick)
          level = level_at(tick)
          on_beat = measure.on_beat?(tick) || finish?(tick)
          into = tick - measure.start
          tune, bass, line, inner = by_role(notes)
          tune = keep_tune(T.must(tune), level:, into:, measure:)
          return resolved(tune, bass: T.must(bass), tick:) unless plays?(tick) || finish?(tick)

          bass = keep_bass(T.must(bass), level:, into:, measure:)
          line = [] unless line_stays?(level:, into:, measure:)
          inner = [
            *line,
            *keep_inner(T.must(inner), around: [*tune, *bass, *line], level:, on_beat:)
          ]
          kept = [*tune, *bass, *with_room(inner, around: tune + bass, measure:)]
          @landings.include?(tick) ? light(kept, measure:) : kept
        end

        # A chord to land on: the tune, and then what costs no finger or is left of them.
        T::Sig::WithoutRuntime.sig { params(notes: T::Array[Part], measure: Songs::Measure).returns(T::Array[Part]) }
        def light(notes, measure:)
          most = @allowance.up_to(Allowance::LANDING, measure:)
          open, fretted = notes.partition { |note| @tab.tuning.include?(note.pitch) }
          order = %i[tune bass figure over line inner]
          open + fretted.sort_by { |note| T.must(order.index(note.role)) }.first(most)
        end

        T::Sig::WithoutRuntime.sig do
          params(notes: T::Array[Part], level: Integer, into: Integer, measure: Songs::Measure)
            .returns(T::Array[Part])
        end
        def keep_tune(notes, level:, into:, measure:)
          return [] if level >= QUICK_TUNE && !(into % HALF_BEAT).zero? && short?(notes)

          lowered(notes, phrase: @height.phrase_of(measure))
        end

        # A phrase that goes too high comes down an octave, if there is room. It moves as one,
        # so that its shape stays and the tune only changes octave where it breathes.
        T::Sig::WithoutRuntime.sig {
          params(notes: T::Array[Part], phrase: T::Array[Songs::Measure]).returns(T::Array[Part])
        }
        def lowered(notes, phrase:)
          return notes unless comes_down?(phrase)

          notes.map { |note| note.moved_to(note.pitch - OCTAVE) }
        end

        T::Sig::WithoutRuntime.sig { params(phrase: T::Array[Songs::Measure]).returns(T::Boolean) }
        def comes_down?(phrase) = !@keep_height && @height.comes_down?(phrase, limit: frets_for(phrase))

        # How high a phrase may go.
        T::Sig::WithoutRuntime.sig { params(phrase: T::Array[Songs::Measure]).returns(Integer) }
        def frets_for(phrase)
          return LOW_FRETS if phrase.any? { |measure| level_of(measure) >= HIGH_TUNE }

          @allowance.highest_fret(phrase)
        end

        T::Sig::WithoutRuntime.sig { params(notes: T::Array[Part]).returns(T::Boolean) }
        def short?(notes) = notes.all? { |note| note.stop - note.start < HALF_BEAT }

        T::Sig::WithoutRuntime.sig do
          params(notes: T::Array[Part], around: T::Array[Part], level: Integer, on_beat: T::Boolean)
            .returns(T::Array[Part])
        end
        def keep_inner(notes, around:, level:, on_beat:)
          bass = around.map(&:pitch).min
          third = on_beat ? kept_third(notes, around:, level:) : []
          return third if level >= INNER || (level >= INNER_OFF_BEAT && !on_beat)

          notes = new_names(notes, around:) | third if level >= DOUBLINGS
          level >= CROWDED ? most_telling(notes, bass:) : notes
        end

        # Without what the chord has already, and what comes back over and over.
        T::Sig::WithoutRuntime.sig { params(notes: T::Array[Part], around: T::Array[Part]).returns(T::Array[Part]) }
        def new_names(notes, around:)
          names = around.map { |note| note.pitch % OCTAVE }
          notes.reject { |note| names.include?(note.pitch % OCTAVE) || drones?(note) }
        end

        # The third of a chord, without which nobody can tell whether it is major or minor. It goes after the other inner
        # notes if it lasts. Where the whole piece has less in its chords, so does the third of a new one, and one without
        # which only one name would be left. The last chord keeps it.
        T::Sig::WithoutRuntime.sig {
          params(notes: T::Array[Part], around: T::Array[Part], level: Integer).returns(T::Array[Part])
        }
        def kept_third(notes, around:, level:)
          bass = around.find { |note| note.role == :bass }&.pitch or return []
          thirds = notes.select { |note| THIRDS.include?((note.pitch - bass) % OCTAVE) }
          thirds = thirds.select { |note| finish?(note.start) || telling_there?(note, around:, level:) }
          thirds.max_by(1, &:pitch)
        end

        T::Sig::WithoutRuntime.sig { params(third: Part, around: T::Array[Part], level: Integer).returns(T::Boolean) }
        def telling_there?(third, around:, level:)
          return true if level < INNER && third.stop - third.start >= BEAT
          return false if level > INNER || level > @way.least

          one_name = around.size > 1 && around.map { |note| note.pitch % OCTAVE }.uniq.one?
          one_name || harmonies.include?(third.start)
        end

        T::Sig::WithoutRuntime.sig { params(note: Part).returns(T::Boolean) }
        def drones?(note) = @drones.include?([note.start, note.pitch])

        # As many inner notes as there is room for: those of a voice first, then those that tell the
        # most about the chord, then new names, then the highest.
        T::Sig::WithoutRuntime.sig do
          params(notes: T::Array[Part], around: T::Array[Part], measure: Songs::Measure)
            .returns(T::Array[Part])
        end
        def with_room(notes, around:, measure:)
          most = @way.running? ? @allowance.up_to(MOST_NOTES, measure:) : LIGHT
          chosen = T.let([], T::Array[Part])
          ranked(notes, around:).each do |note|
            others = around + chosen
            chosen << note if others.size < most && others.all? { |other| apart?(note, other) }
          end

          chosen
        end

        T::Sig::WithoutRuntime.sig { params(notes: T::Array[Part], around: T::Array[Part]).returns(T::Array[Part]) }
        def ranked(notes, around:)
          bass = around.map(&:pitch).min
          names = around.map { |note| note.pitch % OCTAVE }
          notes.sort_by do |note|
            doubled = names.include?(note.pitch % OCTAVE)
            [note.role == :line ? 0 : 1, telling?(note, bass:) ? 0 : 1, doubled ? 1 : 0, -note.pitch]
          end
        end

        T::Sig::WithoutRuntime.sig { params(one: Part, other: Part).returns(T::Boolean) }
        def apart?(one, other)
          low = one.pitch < other.pitch ? one : other
          muddy = low.pitch < (low.role == :bass ? LOW_BASS : LOW)
          (one.pitch - other.pitch).abs >= (muddy ? CLOSEST_LOW : CLOSEST)
        end

        T::Sig::WithoutRuntime.sig { params(note: Part, bass: T.nilable(Integer)).returns(T::Boolean) }
        def telling?(note, bass:) = !bass.nil? && TELLING.include?((note.pitch - bass) % OCTAVE)

        # The third or the seventh if there is one, or else the highest.
        T::Sig::WithoutRuntime.sig { params(notes: T::Array[Part], bass: T.nilable(Integer)).returns(T::Array[Part]) }
        def most_telling(notes, bass:)
          notes.max_by(1) { |note| [telling?(note, bass:) ? 1 : 0, note.pitch] }
        end

        T::Sig::WithoutRuntime.sig do
          params(
            notes: T::Array[Part],
            level: Integer,
            into: Integer,
            measure: Songs::Measure
          )
            .returns(T::Array[Part])
        end
        def keep_bass(notes, level:, into:, measure:)
          return notes if level < BASS_OFF_BEAT
          return [] unless (into % measure.beat).zero?
          return [] if level >= WEAK_BASS && !strong?(into, measure:)
          return [] if level >= BASS_AFTER_FIRST && into.positive?

          notes
        end

        # Notes of a voice between the tune and the bass: on the beats, then on the strong ones, then on the
        # first.
        T::Sig::WithoutRuntime.sig {
          params(level: Integer, into: Integer, measure: Songs::Measure).returns(T::Boolean)
        }
        def line_stays?(level:, into:, measure:)
          return true if level < BASS_OFF_BEAT
          return (into % measure.beat).zero? if level < WEAK_BASS

          level < BASS_AFTER_FIRST ? strong?(into, measure:) : level < QUICK_TUNE && into.zero?
        end

        # The first beat, and the middle one if there is one.
        T::Sig::WithoutRuntime.sig { params(into: Integer, measure: Songs::Measure).returns(T::Boolean) }
        def strong?(into, measure:) = into.zero? || into * 2 == measure.length
      end
    end
  end
end
