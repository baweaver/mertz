# typed: strict
# frozen_string_literal: true

module Mertz
  # Makes a guitar tab from any music. What a guitar can play as written stays as it is.
  # Anything else, such as piano music, is arranged by a plan, or around the tune that is found where a plan would lose it.
  class Maker
    extend T::Sig

    # The share of its notes that a guitar piece loses at the most. Across 122 files of Mertz's, no solo loses more than
    # half a percent.
    MOST_LOST = 0.01

    # The share of its notes that may go to another octave before it matters where the tune went. Of 109 guitar pieces
    # with a track for each voice 106 have no more, and the other three keep their tune all the same.
    MOST_MOVED = 0.05

    # What there is to say about a tab besides the tab.
    class Found < T::Struct
      prop :natural, T.nilable(Grading::Natural)
      prop :easy_enough, T::Boolean, default: true
      prop :highlights, T::Array[T::Range[Integer]], default: []
      prop :slower, T.nilable(Float)
      prop :draft, T.nilable(String)
      prop :fuller, T::Boolean, default: false
      prop :refitted, T.nilable(Integer)

      # The part to arrange around if nobody says where the tune is.
      const :soloist, T.nilable(Voices::Soloist)
    end

    # A tune is arranged without the plan. Every other setting that is given takes the place of what the plan
    # says, and the rest of it stays. bpm is one tempo for the whole piece, and difficulty the hardest the tab may be, from
    # 1 to 10. Without it, an arrangement has only what hands can play, as with :playable, and with :full it has everything
    # that fits on the strings. A plan that sets no limit is full too. tune is where the tune is, to keep it whole over a
    # ringing bass. highlights are measures that may be harder. Without them Mertz looks for the high point itself. hardest
    # is the ABRSM grade that a playable tab stays below, such as 8.5 for Grade 8. With the rhythm that was written it may be
    # half a grade more.
    #
    # Raises if the music has no such measures, or the pickup is too long for it.
    T::Sig::WithoutRuntime.sig do
      params(
        source: Source,
        plan: T.nilable(Arranging::Piano::Plan),
        tuning: String,
        transpose: T.nilable(T.any(Integer, String)),
        capo: Integer,
        pickup: T.nilable(Float),
        bpm: T.nilable(Float),
        difficulty: T.nilable(Arranging::Difficulty),
        highlights: T.nilable(T::Array[T::Range[Integer]]),
        tune: T.nilable(Symbol),
        hardest: Float,
        tremolo: T.nilable(String),
        harmonics: T::Boolean
      )
        .void
    end
    def initialize(
      source,
      plan: nil,
      tuning: Arranging::Converter::AUTO,
      transpose: nil,
      capo: 0,
      pickup: nil,
      bpm: nil,
      difficulty: nil,
      highlights: nil,
      tune: nil,
      hardest: Arranging::Simplifying::WithinGrade::HARDEST,
      tremolo: nil,
      harmonics: false
    )
      @source = T.let(at_tempo(pickup ? source.with_pickup(pickup) : source, bpm:), Source)
      @tuning = tuning
      @transpose = transpose
      @capo = capo
      @hardest = hardest
      @tune = T.let(tune || source.tune || usual_tune(tremolo, plan:), T.nilable(Symbol))
      plan = overruled(plan, tune:, pickup:, bpm:)
      # Whether the music was changed for the guitar, and not only fingered.
      @arranged = T.let(false, T::Boolean)
      # Whether nobody asked for the way that it takes with a tune.
      @chosen = T.let(false, T::Boolean)
      @finish = T.let(Arranging::Finishing::Finish.new(tremolo:, harmonics:), Arranging::Finishing::Finish)
      @difficulty = T.let(difficulty || usual_difficulty(plan), Arranging::Difficulty)
      @wanted = T.let(highlights || plan&.passages, T.nilable(T::Array[T::Range[Integer]]))
      @plan = T.let(plan, T.nilable(Arranging::Piano::Plan))
      @found = T.let(Found.new(soloist: (Voices::Soloist.in(@source.song) unless tune || source.tune || plan)), Found)
      check_places
    end

    # How hard the music is as it was written, once there is a tab. Nil when following a plan.
    T::Sig::WithoutRuntime.sig { returns(T.nilable(Grading::Natural)) }
    def natural = @found.natural

    # Whether the tab is as easy as was asked.
    T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
    def easy_enough = @found.easy_enough

    # The measures that were allowed to be harder, because they matter most.
    T::Sig::WithoutRuntime.sig { returns(T::Array[T::Range[Integer]]) }
    def highlights = @found.highlights

    # How much slower to play it to stay under the ceiling, as a share of its tempo, or nil
    # if it is easy enough or nothing helps.
    T::Sig::WithoutRuntime.sig { returns(T.nilable(Float)) }
    def slower = @found.slower

    # The plan that was drafted for the music, or nil if it needed none.
    T::Sig::WithoutRuntime.sig { returns(T.nilable(String)) }
    def draft = @found.draft

    # Whether there is a fuller version than the tab, of which a hand can't play everything.
    T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
    def fuller? = @found.fuller

    # Whether it goes by the plan that it was given.
    T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
    def follows_plan? = !@plan.nil?

    # Whether it chose a tune without being asked to, once it has made a tab. There is no draft of a plan then.
    T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
    def found_tune? = @chosen || !solo_part.nil?

    # What the part is called that it was arranged around without being asked to, once there is a tab.
    T::Sig::WithoutRuntime.sig { returns(T.nilable(String)) }
    def solo_part = (@found.soloist&.name if @tune == :voice)

    # Whether what is played as written sounds an octave lower than the file says, once there is a tab.
    T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
    def lowered? = !@arranged && own_key? && usual_shift.negative? && refitted.nil?

    # How many semitones up what is played as written went because it didn't fit where it was, or nil.
    T::Sig::WithoutRuntime.sig { returns(T.nilable(Integer)) }
    def refitted = (@found.refitted unless @arranged)

    # Whether the tune that it chose is the highest notes, and not one that moves like a voice.
    T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
    def top_tune? = @chosen && @tune == :top

    # Made the first time, and then remembered.
    T::Sig::WithoutRuntime.sig { returns(Tabs::Tab) }
    def tab = @tab ||= T.let(full.then { |tab| finished(whole? ? tab : eased(tab)) }, T.nilable(Tabs::Tab))

    # Name => tab, for players of different levels.
    T::Sig::WithoutRuntime.sig { returns(T::Hash[Symbol, Tabs::Tab]) }
    def levels
      levels_of_full.call.to_h { |name, tab| [name, finished(moved_like(full, tab), easy: name == :easy)] }
    end

    # Measures => tab, for the longest parts that are easy enough. They come from the full
    # version, or from the main one if that is too hard everywhere.
    T::Sig::WithoutRuntime.sig { returns(T::Hash[T::Range[Integer], Tabs::Tab]) }
    def segments
      parts = Teaching::Segments.new(full).call
      if parts.empty?
        parts = Teaching::Segments.new(Arranging::Simplifying::Levels.new(full, highlights: []).main).call
      end

      parts.to_h { |numbers, tab| [numbers, finished(moved_like(full, tab), source: @source.excerpt(numbers))] }
    end

    # The music for two guitars. Each part is under the ceiling, or thinned like the main
    # version of a solo if there is none.
    T::Sig::WithoutRuntime.sig { returns(T::Array[Tabs::Tab]) }
    def duet
      refuse_capo
      transpose = @transpose || Arranging::Converter::AUTO
      reducer.duet(tuning: @tuning, transpose:).map do |tab|
        levels = Arranging::Simplifying::Levels.new(tab, highlights: @wanted)
        finished(eased(tab, levels:), arranged: true)
      end
    end

    private

    # With what is left of the source in it, unless it is played as it is written.
    T::Sig::WithoutRuntime.sig {
      params(tab: Tabs::Tab, easy: T::Boolean, arranged: T::Boolean, source: Source).returns(Tabs::Tab)
    }
    def finished(tab, easy: false, arranged: @arranged, source: @source)
      @finish.call(tab, easy:, arranged:, song: (source.song if arranged || tab.shed.positive?)).by(@source.composer)
    end

    # The tuning and the semitones that somebody asked for, if they did.
    T::Sig::WithoutRuntime.sig { returns({tuning: T.nilable(String), transpose: T.nilable(Integer)}) }
    def asked
      transpose = @transpose
      {
        tuning: (@tuning unless @tuning == Arranging::Converter::AUTO),
        transpose: (transpose if transpose.is_a?(Integer))
      }
    end

    # The plan with what was asked for in it, or none for a tune.
    T::Sig::WithoutRuntime.sig do
      params(
        plan: T.nilable(Arranging::Piano::Plan),
        tune: T.nilable(Symbol),
        pickup: T.nilable(Float),
        bpm: T.nilable(Float)
      )
        .returns(T.nilable(Arranging::Piano::Plan))
    end
    def overruled(plan, tune:, pickup:, bpm:)
      return if plan.nil? || tune

      plan = plan.overruled(**asked, bpm:)
      pickup ? plan.with_pickup(pickup, song: @source.song) : plan
    end

    # A plan that sets no limit has none.
    T::Sig::WithoutRuntime.sig { params(plan: T.nilable(Arranging::Piano::Plan)).returns(Arranging::Difficulty) }
    def usual_difficulty(plan) = plan ? plan.difficulty || Arranging::FULL : Arranging::PLAYABLE

    # Tremolo needs to know what the tune is. A soloist has it, or else it is on top.
    T::Sig::WithoutRuntime.sig {
      params(tremolo: T.nilable(String), plan: T.nilable(Arranging::Piano::Plan)).returns(T.nilable(Symbol))
    }
    def usual_tune(tremolo, plan:)
      return if tremolo.nil? || plan

      Voices::Soloist.in(@source.song) ? :voice : :top
    end

    # What was heard in a recording was counted at its tempo already.
    T::Sig::WithoutRuntime.sig { params(source: Source, bpm: T.nilable(Float)).returns(Source) }
    def at_tempo(source, bpm:) = bpm && !source.heard ? source.at_tempo(bpm) : source

    T::Sig::WithoutRuntime.sig { void }
    def check_places
      last = @source.with_pickup(@plan&.pickup || @source.pickup).song.measures.fetch(-1).number
      missing = @wanted&.find { |numbers| numbers.begin > last } or return
      raise Error, "There are no measures #{Arranging::Piano::Plan.place_of(missing)}. The last one is #{last}."
    end

    # The arrangers have no capo.
    T::Sig::WithoutRuntime.sig { void }
    def refuse_capo
      return if @capo.zero?

      raise(
        Error,
        "--capo only goes with music that is played as it is written, and this has to be arranged. " \
          "Leave it out, or use --transpose to change the key."
      )
    end

    # Making a tab easier forgets how far the music was moved.
    T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, easier: Tabs::Tab).returns(Tabs::Tab) }
    def moved_like(tab, easier) = easier.transposed(by: tab.result.transpose)

    T::Sig::WithoutRuntime.sig { returns(Tabs::Tab) }
    def made
      plan = @plan
      refuse_capo if plan || (@tune && @tune != :found)
      @arranged = !plan.nil?
      return follow(plan) if plan

      written = as_written
      @found.natural = Grading::Natural.of(written)
      return whole(moved_to_fit(written)) if stays?(written)

      refuse_capo
      @arranged = true
      @tune ? solo : arranged
    end

    # Whether it is played as it was written. Nobody has to find the tune of what is guitar music already. A soloist has
    # to be there as whole as a tune that is looked for, and what was heard in a recording has to be in reach of a hand.
    T::Sig::WithoutRuntime.sig { params(written: Tabs::Tab).returns(T::Boolean) }
    def stays?(written)
      return for_guitar?(written) if @tune == :found || (@tune.nil? && (@found.soloist || @source.heard))

      @tune.nil? && fits?(written)
    end

    # Around a soloist, if there is one, or by a plan, if that carries the tune.
    T::Sig::WithoutRuntime.sig { returns(Tabs::Tab) }
    def arranged
      if @found.soloist
        @tune = :voice
        return solo
      end

      # A recording doesn't say which hand played what, so there is no plan, and nothing to compare.
      return chosen(finder.call(**setting), tune: :found) if song.tracks.count(&:any?) < 2

      planned = by_plan
      planned && comparison.enough?(planned) ? planned : with_found_tune(planned)
    end

    # Over a bass, with the tune that is found in it, unless what the plan made is better.
    T::Sig::WithoutRuntime.sig { params(planned: T.nilable(Tabs::Tab)).returns(Tabs::Tab) }
    def with_found_tune(planned)
      tab = finder(quick: true).call(**setting)
      kept = planned && tried(planned, found: false)
      written = tried(tab, found: true)
      return with_top(planned, written: kept) if planned && kept && !comparison.better?(written, planned: kept)

      with_top(chosen(tab, tune: :found), written:)
    end

    # Over the same bass, with the highest notes for the tune, if that is worth more than a tab that has too little of the
    # top line. It is where the tune lies on top of chords or quick figures, and what moves like a voice is somewhere
    # else. written is what would be written of the other tab.
    T::Sig::WithoutRuntime.sig { params(other: Tabs::Tab, written: Tabs::Tab).returns(Tabs::Tab) }
    def with_top(other, written:)
      return other if comparison.settled?(written)

      reducer = Arranging::Solo::Reducer.new(plain_song, title: @source.heading, tune: :top, quick: true)
      tab = reducer.call(**setting)
      comparison.better?(tried(tab, found: true), planned: written) ? chosen(tab, tune: :top) : other
    end

    # Notes that a tab was made around a tune that nobody asked for.
    T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, tune: Symbol).returns(Tabs::Tab) }
    def chosen(tab, tune:)
      @tune = tune
      @chosen = true
      @found.draft = nil
      tab
    end

    # What would be written of a tab, to compare it with another. A hard one may lose its tune where another keeps it.
    # For a number both are compared as they are.
    T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, found: T::Boolean).returns(Tabs::Tab) }
    def tried(tab, found:)
      return tab if @difficulty.is_a?(Integer) || @difficulty == Arranging::FULL

      moved_like(tab, levels_of(tab, placed: found).main)
    end

    T::Sig::WithoutRuntime.sig { returns(Arranging::Comparison) }
    def comparison = @comparison ||= T.let(Arranging::Comparison.new(plain_song), T.nilable(Arranging::Comparison))

    # The tune over a ringing bass, in the best key unless one was asked for.
    T::Sig::WithoutRuntime.sig { returns(Tabs::Tab) }
    def solo = reducer.call(**setting)

    T::Sig::WithoutRuntime.sig { returns({tuning: String, transpose: T.any(Integer, String)}) }
    def setting = {tuning: @tuning, transpose: @transpose || Arranging::Converter::AUTO}

    # A singer's tune is whole in every key, so the ones that look best are enough to try. In 48 songs it took less than
    # half the time, and 44 came out the same.
    T::Sig::WithoutRuntime.sig { returns(Arranging::Solo::Reducer) }
    def reducer
      return finder if @tune == :found

      tune = @tune || (@found.soloist ? :voice : :top)
      # What was heard in a recording is made for a guitar before it gets here.
      most = Grading::Demand.new(song).ceiling if @source.heard && tune == :line
      found = @found.soloist&.leading(song) || song
      Arranging::Solo::Reducer.new(found, title: @source.heading, tune:, most:, quick: tune == :voice)
    end

    # For a tune that has to be found first. quick takes less time to choose a key.
    T::Sig::WithoutRuntime.sig { params(quick: T::Boolean).returns(Arranging::Solo::Reducer) }
    def finder(quick: false)
      Arranging::Solo::Reducer.new(Voices::FoundTune.split(plain_song), title: @source.heading, tune: :line, quick:)
    end

    # As hard as was asked for.
    T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, levels: Arranging::Simplifying::Levels).returns(Tabs::Tab) }
    def eased(tab, levels: levels_of_full)
      ceiling = @difficulty
      return under(tab, ceiling:) if ceiling.is_a?(Integer)
      return tab if ceiling == Arranging::FULL

      easier = levels.main
      @found.fuller ||= easier.spans != tab.spans
      moved_like(tab, easier)
    end

    # What a guitar plays as it was written stays whole, unless there is a number to stay under.
    T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
    def whole? = !@arranged && !@difficulty.is_a?(Integer)

    # Everything that fits on the strings, however hard it is.
    T::Sig::WithoutRuntime.sig { returns(Tabs::Tab) }
    def full = @full ||= T.let(made.slurred, T.nilable(Tabs::Tab))

    T::Sig::WithoutRuntime.sig { returns(Arranging::Simplifying::Levels) }
    def levels_of_full = levels_of(full, placed: !@tune.nil?)

    # The easier versions of a tab, which take a while. A part of a song may be as hard as the song.
    T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, placed: T::Boolean).returns(Arranging::Simplifying::Levels) }
    def levels_of(tab, placed:)
      @levels ||= T.let({}.compare_by_identity, T.nilable(T::Hash[Tabs::Tab, Arranging::Simplifying::Levels]))
      @levels[tab] ||= Arranging::Simplifying::Levels.new(
        tab,
        highlights: @wanted,
        most: Grading::Demand.new(@source.whole || (placed ? plain_song : song)).ceiling,
        hardest: @hardest,
        keep_height: keep_height?,
        placed:,
        written: song.notes.map { |start, stop, pitch| [start.round, stop.round, pitch + tab.result.transpose] }
      )
    end

    # Leaves notes out until the tab is under the ceiling.
    T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, ceiling: Integer).returns(Tabs::Tab) }
    def under(tab, ceiling:)
      @found.highlights = @wanted || [Arranging::Simplifying::Climax.new(tab).measures].compact
      simplifier = Arranging::Simplifying::Simplifier.new(
        tab,
        ceiling:,
        highlights:,
        keep_height: keep_height? || (!@tune.nil? && !@chosen && ceiling >= Arranging::Simplifying::Allowance::FREE)
      )
      easier = simplifier.call
      @found.easy_enough = simplifier.strain(easier).round <= ceiling
      @found.slower = simplifier.tempo_for(easier) unless easy_enough
      @found.draft = draft&.then { |text| note_highlights(text) }
      moved_like(tab, easier)
    end

    # Adds what was found to the plan, so that a person can change it.
    T::Sig::WithoutRuntime.sig { params(draft: String).returns(String) }
    def note_highlights(draft)
      places = highlights.map { |numbers| Arranging::Piano::Plan.place_of(numbers) }
      draft + YAML.dump("highlights" => places).delete_prefix("---\n")
    end

    T::Sig::WithoutRuntime.sig { returns(Songs::Midi::Song) }
    def song = @tune ? plain_song : @source.song

    # Whoever arranges a tune doesn't play trills that are written out. They go first, since the strokes of a trill
    # run on into a chord that is rolled after it.
    T::Sig::WithoutRuntime.sig { returns(Songs::Midi::Song) }
    def plain_song
      @plain_song ||= T.let(
        Voices::Rolls.new(Voices::Trills.new(@source.song).call).call,
        T.nilable(Songs::Midi::Song)
      )
    end

    # A tune that was put in its octave on purpose stays there. Nobody asked for one that Mertz chose to look for, so
    # that may come down for an easy tab.
    T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
    def keep_height? = !@chosen && %i[line found].include?(@tune)

    # Nil if no hand can play what the draft asks for.
    T::Sig::WithoutRuntime.sig { returns(T.nilable(Tabs::Tab)) }
    def by_plan
      draft = Arranging::Piano::PlanDraft
        .new(song, title: @source.title, difficulty: (@difficulty unless @difficulty == Arranging::FULL), **asked)
      texts = [draft.to_s, draft.by_phrase].compact
      made = texts.filter_map { |text| followed(text)&.then { |tab| [text, tab] } }
      best = made.size > 1 ? made.max_by { |_, tab| comparison.worth(tried(tab, found: false)) } : made.first
      @found.draft, tab = best
      tab
    rescue Error
      nil
    end

    # Nil if no hand can play it.
    T::Sig::WithoutRuntime.sig { params(text: String).returns(T.nilable(Tabs::Tab)) }
    def followed(text)
      follow(Arranging::Piano::Plan.parse(text))
    rescue Error
      nil
    end

    T::Sig::WithoutRuntime.sig { params(plan: Arranging::Piano::Plan).returns(Tabs::Tab) }
    def follow(plan) = Arranging::Piano::Arranger.new(song, plan:, title: @source.heading).call

    T::Sig::WithoutRuntime.sig { returns(Tabs::Tab) }
    def as_written = fingered(transpose: own_key? ? usual_shift : T.must(@transpose))

    T::Sig::WithoutRuntime.sig { params(transpose: T.any(Integer, String)).returns(Tabs::Tab) }
    def fingered(transpose:)
      Arranging::Converter.call(
        song,
        title: @source.heading,
        tuning: @tuning,
        transpose:,
        capo: @capo,
        octaves: !@source.heard
      )
    end

    # In another octave or key, if much of it doesn't fit where it is. What somebody asked for stays, and so does a
    # recording, which people play along with.
    T::Sig::WithoutRuntime.sig { params(written: Tabs::Tab).returns(Tabs::Tab) }
    def moved_to_fit(written)
      return written if !@transpose.nil? || @source.heard || Arranging::Height.fits?(written)

      best = Arranging::Height.new(song).best(tuning: written.result.tuning, now: usual_shift)
      tab = fingered(transpose: best)
      return written unless Arranging::Height.better?(tab, written)

      @found.refitted = best
      tab
    end

    # With every note in the octave that it was written in, as far as hands get there.
    T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(Tabs::Tab) }
    def whole(tab) = Arranging::AsWritten.new(song, title: @source.heading, capo: @capo).call(tab)

    # Whether it is tried in its own key. Before looking for a tune it is, though any key would do, because
    # guitar music suits the key it is in.
    T::Sig::WithoutRuntime.sig { returns(T::Boolean) }
    def own_key? = @transpose.nil? || (@tune == :found && @transpose == Arranging::Converter::AUTO)

    # Guitar music is written an octave above where it sounds, and some files keep the
    # written pitch. Few guitar pieces never go below the open fourth string.
    T::Sig::WithoutRuntime.sig { returns(Integer) }
    def usual_shift
      high = @source.guitar_page || song.notes.all? { |_, _, pitch| pitch > Guitar::OPEN_D }
      high && !@source.heard ? -OCTAVE : 0
    end

    # Whether nearly every note is where it was written, though it may be piano music on one track.
    T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T::Boolean) }
    def for_guitar?(tab)
      result = tab.result
      result.dropped.size + result.octaved.size <= MOST_LOST * tab.note_count && Arranging::Comparison.reachable?(tab)
    end

    # Music on a single track can't be split between two hands, so it stays as it is. Any other fits if it is nearly all
    # there, and the tune wasn't torn between octaves to keep it so.
    T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T::Boolean) }
    def fits?(tab)
      return true if song.tracks.count(&:any?) < 2

      result, notes = tab.result, tab.note_count
      return false if result.dropped.size > MOST_LOST * notes || !Arranging::Comparison.reachable?(tab)

      result.moved + result.octaved.values.sum <= MOST_MOVED * notes || comparison.carried?(tab)
    end
  end

  # A guitar tab from any music: a file or a web address in, a Tabs::Tab out. options are those of
  # Maker, such as difficulty: 4.
  T::Sig::WithoutRuntime.sig { params(name: T.any(String, Pathname), options: T.untyped).returns(Tabs::Tab) }
  def self.tab(name, **options)
    source = Source.open(name.to_s, bpm: options[:bpm])
    T.unsafe(Maker).new(source, **options).tab
  end
end
