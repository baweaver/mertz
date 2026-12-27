# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module ArtSong
      # What happened while arranging: the finished tab, the same notes as MIDI before
      # any fingering, and a line about each decision.
      class Arrangement < T::Struct
        const :tab, Tabs::Tab
        const :midi, String
        const :log, T::Array[String]

        # Percent of the tune's notes kept as written.
        const :tune_kept, Integer
      end

      # One song, from a MIDI score with three tracks (voice, right hand, left hand) to
      # a fingered guitar solo. The same inputs always give the same output.
      class Arranger
        extend T::Sig

        TRACKS = 3
        METER = T.let([4, 4].freeze, [Integer, Integer])

        # Frets the hand has to move before a bridge helps.
        BRIDGE_SHIFT = 2

        # What it costs the solver to leave a bridge out.
        BRIDGE_PRICE = 3

        # Best first.
        BRIDGE_STRINGS = T.let(
          [Guitar::HIGH_E, Guitar::OPEN_B, Guitar::OPEN_G, Guitar::OPEN_D].freeze,
          T::Array[Integer]
        )

        # In ticks. Anything closer than this fills the gap.
        SMALLEST_GAP = 6

        # Taking a note away can expose another clash.
        CLASH_PASSES = 8

        # Changes the tune to these edits, applied last. Keys are measure.beat (12.1.5 is
        # beat 1 and a half), tabs run from low E to high E.
        #
        #   {"grips": {"29.3": "x 0 0 7 7 8"}, "remove": ["12.1.5"],
        #    "bell": {"from": 45, "to": 51, "beats": [1, 3], "pitch": 40, "alone_from": 49}}
        Edits = T.type_alias { T::Hash[String, T.untyped] }

        # Dynamics, tone words and harmonics:
        #
        #   {"cues": [{"at": 32.3, "dynamic": "ff", "words": "dolce", "hairpin": "crescendo"}],
        #    "harmonics": [{"at": 8.1, "pitch": 64}]}
        Expression = T.type_alias { T::Hash[String, T.untyped] }

        # rules corrects the harmony, clears clashes and tolls the ending. low names two
        # measures between which the tune stays in the lower octave. bpm is the tempo to
        # print. intro_from is a finished version whose introduction to keep.
        sig do
          params(
            score: String,
            title: String,
            transpose: Integer,
            tuning: String,
            low: T::Array[T.any(Integer, Float)],
            bpm: T.nilable(Integer),
            rules: T::Boolean,
            edits: T.nilable(Edits),
            expression: T.nilable(Expression),
            intro_from: T.nilable(String),
            hand: Guitar::Hand
          )
            .void
        end
        def initialize(
          score,
          title:,
          transpose: 0,
          tuning: "standard",
          low: [],
          bpm: nil,
          rules: false,
          edits: nil,
          expression: nil,
          intro_from: nil,
          hand: Guitar::Hand.fitted
        )
          @song = T.let(Songs::Midi.read(score), Songs::Midi::Song)
          @title = title
          @hand = hand
          @tuning_name = tuning
          @tuning = T.let(Guitar::Fretboard.parse_tuning(tuning), T::Array[Integer])
          @bpm = bpm
          @edits = edits
          @expression = expression
          @intro_from = intro_from
          @reduction = T.let(reduce(transpose:, low:), Reduction)
          @rules = T.let(rules ? new_rules : nil, T.nilable(Rules))
          @draft = T.let(Draft.new(notes: []), Draft)
          @cues = T.let([], T::Array[Tabs::Cue])
          @log = T.let([], T::Array[String])
        end

        sig { returns(Arrangement) }
        def call
          compose
          @expression&.then { |expression| add_expression(expression) }
          if @rules
            @log << "harmony: #{@rules.stay_in_harmony(@draft)}" << @rules.toll(@draft)
          end

          @edits&.then { |edits| apply_edits(edits) }
          tab = bridge_shifts(finger)
          tab = clear_clashes(tab) if @rules
          tune_kept = tune_kept_in(tab)
          highest = tab.steps.flat_map { |step| step.shape.frets }.max
          @log <<
            "#{@title}: #{tab.level}/10, #{tab.note_count} notes, " \
              "#{tab.result.dropped.size} left out, highest fret #{highest}"
          @log << "melody: #{tune_kept}% of its notes kept as written"
          Arrangement.new(tab:, midi: unfingered, log: @log, tune_kept:)
        end

        private

        # The track with the fewest notes is the singer, and the lower of the others is
        # the left hand.
        sig { params(transpose: Integer, low: T::Array[T.any(Integer, Float)]).returns(Reduction) }
        def reduce(transpose:, low:)
          check_score
          parts = @song.parts
          voice = T.must(parts.min_by(&:size))
          left, right = parts.reject { |part| part.equal?(voice) }.sort_by { |part|
            part.sum(&:last).fdiv(part.size)
          }
          Reduction.new(
            voice:,
            right: T.must(right),
            left: T.must(left),
            shift: transpose,
            low_bars: low
          )
        end

        sig { void }
        def check_score
          count = @song.parts.size
          if count != TRACKS
            raise(
              Error,
              "expected voice, right hand and left hand on three tracks; found #{count}. " \
                "For a piano piece, use Piano::Arranger."
            )
          end

          if @song.meters.any? { |_, beats, type| [beats, type] != METER }
            raise Error, "only 4/4 is supported so far"
          end
        end

        sig { returns(Rules) }
        def new_rules = Rules.new(reduction: @reduction, tuning: @tuning)

        # --- writing the notes -------------------------------------------------------

        sig { void }
        def compose
          roles = @reduction.roles
          log_plan(roles.plan)
          introduction = @reduction.introduction
          opening = saved_introduction(introduction.notes) || introduction.notes
          opening_strikes = opening.map { |start, _, pitch| [start, pitch] }
          @draft = first_draft(roles, opening:, melody: introduction.melody)
          @draft.keep |= opening_strikes
          fixed = @rules ? right_the_bass(@rules) : roles.fixed
          Lament.new(draft: @draft, reduction: @reduction, tuning: @tuning, rules: @rules).add
          @draft.arpeggios = @draft.priced(Lament::ARPEGGIO_PRICE)
          @draft.keep = @draft.melody | fixed | @draft.soft.keys | opening_strikes
          @draft.soft = @draft.soft.reject { |note, _| @draft.melody.include?(note) }
        end

        sig { params(plan: T::Hash[Integer, String]).void }
        def log_plan(plan)
          plan.keys.group_by { |bar| plan[bar] }.each do |kind, bars|
            @log << "#{kind}: measures #{bars.map { |bar| bar + 1 }.sort.join(", ")}"
          end
        end

        # The introduction, and the song from where the singer comes in.
        sig do
          params(
            roles: Reduction::Roles,
            opening: T::Array[Span],
            melody: T::Set[Strike]
          )
            .returns(Draft)
        end
        def first_draft(roles, opening:, melody:)
          entry = @reduction.entry
          Draft.new(
            notes: (opening + roles.notes.select { |start, _, _| start >= entry }).sort,
            melody: melody | roles.lead.select { |start, _| start >= entry },
            keep: roles.fixed,
            soft: roles.soft,
            plan: roles.plan
          )
        end

        # Comes first, so that the chords are built on it. Returns the notes to keep.
        sig { params(rules: Rules).returns(T::Set[Strike]) }
        def right_the_bass(rules)
          @log << "first pass: #{rules.stay_in_harmony(@draft)}; #{rules.open_bass(@draft)}"
          @draft.keep
        end

        # The introduction of a finished version, note for note, with lengths from the score.
        sig { params(written: T::Array[Span]).returns(T.nilable(T::Array[Span])) }
        def saved_introduction(written)
          path = @intro_from or return

          stops = written.to_h { |start, stop, pitch| [[start, pitch % OCTAVE], stop] }
          chords = Judging::Audit
            .new(path)
            .chords
            .take_while { |chord| T.must(chord.first).start < @reduction.entry }
          chords.flat_map do |chord|
            start = T.must(chord.first).start
            pitches = chord.map { |note| T.must(@tuning[note.string]) + note.fret }.uniq
            pitches.map { |pitch| [start, stops.fetch([start, pitch % OCTAVE], start + BEAT), pitch] }
          end
        end

        # --- changes made by hand ----------------------------------------------------

        # A place such as 12.1.5 (measure 12, beat 1 and a half), in ticks.
        sig { params(place: String).returns(Integer) }
        def tick_at(place)
          measure, beat = place.split(".", 2)
          (measure.to_i - 1) * BAR + ((beat || 1).to_f * BEAT - BEAT).round(half: :even).to_i
        end

        sig { params(expression: Expression).void }
        def add_expression(expression)
          cues = expression.fetch("cues").map { |cue| read_cue(cue) }
          @cues = Common::Sorting.stable_sort_by(cues, &:tick)
          bells = expression.fetch("harmonics", []).map { |bell|
            [tick_at(bell["at"].to_s), bell["pitch"]]
          }
          sounding = bells.map { |tick, pitch| [tick, tick + HALF, pitch] }
          @draft.harmonics = bells.to_set
          @draft.notes = (@draft.notes + sounding).uniq.sort
          @draft.melody |= bells
          @draft.keep |= bells
        end

        sig { params(cue: T::Hash[String, T.untyped]).returns(Tabs::Cue) }
        def read_cue(cue)
          Tabs::Cue.new(
            tick: tick_at(cue["at"].to_s),
            dynamic: cue["dynamic"],
            words: cue["words"],
            hairpin: cue["hairpin"]
          )
        end

        sig { params(edits: Edits).void }
        def apply_edits(edits)
          tune = @draft.melody.sort.to_h
          edits.fetch("remove", []).each do |place|
            raise Error, "#{place}: that note is the tune" if tune.key?(tick_at(place))

            @draft.notes = @draft.notes.reject { |start, _, _| start == tick_at(place) }
          end

          ring_bell(edits["bell"]) if edits["bell"]
          edits.fetch("grips", {}).each { |place, frets| hold(tick_at(place), frets:, tune:) }
          @draft.notes = @draft.notes.uniq.sort
          @draft.melody = tune.to_a.to_set
        end

        # Replaces whatever is struck at a moment with a chord such as "x 0 0 7 7 8".
        sig { params(tick: Integer, frets: String, tune: T::Hash[Integer, Integer]).void }
        def hold(tick, frets:, tune:)
          places = frets.split.each_with_index.filter_map { |fret, string|
            [string, fret.to_i] unless fret == "x"
          }
          @draft.exact[tick] = places
          pitches = places.map { |string, fret| T.must(@tuning[string]) + fret }.uniq
          stops = @draft.stops_at(tick)
          sung = tune[tick]
          if sung && !pitches.include?(sung)
            top = tune[tick] = T.must(pitches.max)
            stops[top] = stops.fetch(sung, tick + BEAT)
            log_new_tune(tick, from: sung, to: top)
          end

          stops = pitches.to_h { |pitch| [pitch, stops.fetch(pitch, tick + HALF)] }
          @draft.replace(tick, stops:)
        end

        sig { params(tick: Integer, from: Integer, to: Integer).void }
        def log_new_tune(tick, from:, to:)
          before, after = Theory::Semitones.note_name(from), Theory::Semitones.note_name(to)
          @log << "measure #{tick / BAR + 1}: tune note #{before} becomes #{after}"
        end

        # Tolls one note through some measures. From alone_from on, the notes added
        # around it go.
        sig { params(bell: T::Hash[String, T.untyped]).void }
        def ring_bell(bell)
          pitch = bell["pitch"]
          alone = tick_at(bell["alone_from"].to_s) if bell["alone_from"]
          last = tick_at((bell["to"] + 1).to_s)
          strokes = (bell["from"]..bell["to"]).to_a.product(bell["beats"]).map { |measure, beat|
            tick_at("#{measure}.#{beat}")
          }
          @draft.notes = @draft.notes.reject do |start, _, other|
            fades = alone && start >= alone && start < last && @draft.soft.key?([start, other])
            fades || (strokes.include?(start) && other < Rules::LOWEST_WITH_BELL)
          end
          strokes.each do |tick|
            @draft.notes += [[tick, tick + HALF, pitch]]
            @draft.keep << [tick, pitch]
            @draft.soft.delete([tick, pitch])
          end
        end

        # --- fingering ---------------------------------------------------------------

        sig { returns(String) }
        def unfingered = Songs::Midi.write(@draft.notes, like: @song)

        sig { returns(Tabs::Tab) }
        def finger
          constraints = Guitar::Constraints.new(
            held: @draft.keep,
            soft: @draft.soft,
            tune: @draft.melody,
            exact: @draft.exact
          )
          markings = Tabs::Markings.new(
            lead: @draft.melody.sort.to_h,
            cues: @cues,
            harmonics: @draft.harmonics
          )
          # The notes go through MIDI on purpose. When a pitch is struck again while it
          # still sounds, the order of its note-offs settles how long each one lasts.
          song = Songs::Midi.read(unfingered)
          converter = Converter.new(song, title: @title, hand: @hand)
          converter.tab(tuning: @tuning_name, constraints:, markings:, bpm: @bpm)
        end

        # Puts an open string in the eighth before a shift, where there is a gap or only
        # an arpeggio note, so something rings while the hand moves.
        sig { params(tab: Tabs::Tab).returns(Tabs::Tab) }
        def bridge_shifts(tab)
          bridges = shifts_in(tab).filter_map do |step|
            pitch = bridge_before(step)
            [step.tick - EIGHTH, step.tick, pitch] if pitch && in_harmony?(step.tick - EIGHTH, pitch:)
          end

          starts = bridges.map(&:first)
          others = @draft.notes.reject { |start, _, _| starts.include?(start) }
          @draft.notes = (others + bridges).uniq.sort
          bridges.each do |start, _, pitch|
            @draft.keep << [start, pitch]
            @draft.soft[[start, pitch]] = BRIDGE_PRICE
          end

          measures = starts.map { |tick| tick / BAR + 1 }.uniq.sort
          @log << "#{bridges.size} open-string bridges before shifts, measures #{measures.join(", ")}"
          finger
        end

        # Without rules, anything goes.
        sig { params(tick: Integer, pitch: Integer).returns(T::Boolean) }
        def in_harmony?(tick, pitch:)
          rules = @rules
          rules.nil? || rules.chord(tick).include?(pitch % OCTAVE)
        end

        # The moments the hand has just moved to, with a free eighth before them.
        sig { params(tab: Tabs::Tab).returns(T::Array[Guitar::Step]) }
        def shifts_in(tab)
          hand = T.let(nil, T.nilable(Integer))
          last = 0
          tab.steps.select do |step|
            before = hand
            hand, = Guitar::Hand.fitted.move(hand, shape: step.shape)
            free = room_before?(step, last:)
            last = step.tick
            free && before && hand && (hand - before).abs >= BRIDGE_SHIFT
          end
        end

        # Whether the eighth before a moment is free. An arpeggio note there doesn't count,
        # since a bridge can take its place. last is when the moment before came.
        sig { params(step: Guitar::Step, last: Integer).returns(T::Boolean) }
        def room_before?(step, last:)
          slot = step.tick - EIGHTH
          return false if slot < @reduction.entry || slot <= last

          @draft.notes.none? do |start, _, pitch|
            start > slot -
              SMALLEST_GAP &&
              start < step.tick &&
              !@draft.arpeggios.include?([start, pitch])
          end
        end

        # An open string that belongs to the key, stays under the next chord and doesn't
        # grind against anything near.
        sig { params(step: Guitar::Step).returns(T.nilable(Integer)) }
        def bridge_before(step)
          near = @draft
            .notes
            .select { |start, _, _| start.between?(step.tick - EIGHTH - BEAT, step.tick) }
            .map(&:last)
          scale = @reduction.key.line(up: false)
          BRIDGE_STRINGS.find do |pitch|
            scale.include?(pitch % OCTAVE) &&
              pitch < T.must(step.shape.pitches.max) &&
              !near.include?(pitch) &&
              near.none? { |other| Theory::Semitones.grinds?(pitch, other) }
          end
        end

        # Removes added notes that clash. Chords chosen by hand are left alone, like
        # the tune.
        sig { params(tab: Tabs::Tab).returns(Tabs::Tab) }
        def clear_clashes(tab)
          by_hand = @draft.exact.flat_map { |tick, places|
            places.map { |string, fret| [tick, T.must(@tuning[string]) + fret] }
          }
          safe = @draft.melody | by_hand
          removed = T.let(Set.new, T::Set[Strike])
          CLASH_PASSES.times do
            bad = Rules.clashes(tab.steps, safe:)
            break if bad.empty?

            removed |= bad
            @draft.notes = @draft.notes.reject { |start, _, pitch| bad.include?([start, pitch]) }
            tab = finger
          end

          left = Rules.clashes(tab.steps, safe:).size
          @log << "clashes: #{removed.size} notes removed, #{left} left"
          tab
        end

        sig { params(tab: Tabs::Tab).returns(Integer) }
        def tune_kept_in(tab)
          played = tab
            .steps
            .flat_map { |step|
              step.shape.pitches.map { |pitch| [step.tick, pitch] }
            }
            .to_set
          (100.0 * (@draft.melody & played).size / @draft.melody.size).round
        end
      end
    end
  end
end
