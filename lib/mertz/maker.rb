# typed: strict
# frozen_string_literal: true

module Mertz
  # Makes a guitar tab from any music. What a guitar can play as written stays as it is.
  # Anything else, such as piano music, is arranged by a plan.
  class Maker
    extend T::Sig

    # What guitar music hardly ever does. Across 122 files of Mertz's, no solo loses more
    # than half a percent of its notes, and none has more than one moment in a hundred past
    # the neck joint.
    MOST_LOST = 0.01
    MOST_HIGH = 0.03

    # How hard the music is as it was written, once there is a tab. Nil when following a plan.
    sig { returns(T.nilable(Grading::Natural)) }
    attr_reader :natural

    # Whether the tab is as easy as was asked.
    sig { returns(T::Boolean) }
    attr_reader :easy_enough

    # The measures that were allowed to be harder, because they matter most.
    sig { returns(T::Array[T::Range[Integer]]) }
    attr_reader :highlights

    # How much slower to play it to stay under the ceiling, as a share of its tempo, or nil
    # if it is easy enough or nothing helps.
    sig { returns(T.nilable(Float)) }
    attr_reader :slower

    # The plan that was drafted for the music, or nil if it needed none.
    sig { returns(T.nilable(String)) }
    attr_reader :draft

    # pickup overrules what the source says. difficulty is the hardest the tab may be, from
    # 1 to 10, and tune is where the tune is, to keep it whole over a ringing bass. Both overrule
    # the plan. highlights are measures that may be harder. Without them Mertz looks for the high
    # point itself.
    sig do
      params(
        source: Source,
        plan: T.nilable(Arranging::Piano::Plan),
        tuning: String,
        transpose: T.nilable(T.any(Integer, String)),
        capo: Integer,
        pickup: T.nilable(Float),
        difficulty: T.nilable(Integer),
        highlights: T.nilable(T::Array[T::Range[Integer]]),
        tune: T.nilable(Symbol),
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
      difficulty: nil,
      highlights: nil,
      tune: nil,
      tremolo: nil,
      harmonics: false
    )
      @source = source
      @plan = plan
      @tuning = tuning
      @transpose = transpose
      @capo = capo
      # Tremolo needs to know what the tune is.
      @tune = T.let(tune || source.tune || (:top if tremolo && !plan), T.nilable(Symbol))
      @finish = T.let(Arranging::Finishing::Finish.new(tremolo:, harmonics:), Arranging::Finishing::Finish)
      @pickup = T.let(pickup || source.pickup, Float)
      @difficulty = T.let(difficulty || plan&.difficulty, T.nilable(Integer))
      @wanted = T.let(highlights || plan&.passages, T.nilable(T::Array[T::Range[Integer]]))
      @highlights = T.let([], T::Array[T::Range[Integer]])
      @draft = T.let(nil, T.nilable(String))
      @slower = T.let(nil, T.nilable(Float))
      @natural = T.let(nil, T.nilable(Grading::Natural))
      @easy_enough = T.let(true, T::Boolean)
    end

    sig { returns(Tabs::Tab) }
    def tab = @finish.call(eased(made))

    # Name => tab, for players of different levels.
    sig { returns(T::Hash[Symbol, Tabs::Tab]) }
    def levels
      tabs = Arranging::Simplifying::Levels
        .new(made, highlights: @wanted, most: Grading::Demand.new(song).ceiling, keep_height: keep_height?)
        .call
      tabs.to_h { |name, tab| [name, @finish.call(tab, easy: name == :easy)] }
    end

    # Measures => tab, for the longest parts that are easy enough. They come from the full
    # version, or from the main one if that is too hard everywhere.
    sig { returns(T::Hash[T::Range[Integer], Tabs::Tab]) }
    def segments
      full = made
      parts = Teaching::Segments.new(full).call
      if parts.empty?
        parts = Teaching::Segments.new(Arranging::Simplifying::Levels.new(full, highlights: []).main).call
      end

      parts.transform_values { |tab| @finish.call(tab) }
    end

    # The music for two guitars. Each part is under the ceiling, or thinned like the main
    # version of a solo if there is none.
    sig { returns(T::Array[Tabs::Tab]) }
    def duet
      transpose = @transpose || Arranging::Converter::AUTO
      reducer.duet(tuning: @tuning, transpose:).map do |tab|
        easier = @difficulty ? eased(tab) : Arranging::Simplifying::Levels.new(tab, highlights: @wanted).main
        @finish.call(easier)
      end
    end

    private

    sig { returns(Tabs::Tab) }
    def made
      return follow(@plan) if @plan

      written = as_written
      @natural = Grading::Natural.of(written)
      # Nobody has to find the tune of what is guitar music already.
      return written if @tune == :found ? for_guitar?(written) : @tune.nil? && fits?(written)

      @tune ? solo : arranged || written
    end

    # The tune over a ringing bass, in the best key unless one was asked for.
    sig { returns(Tabs::Tab) }
    def solo
      reducer.call(tuning: @tuning, transpose: @transpose || Arranging::Converter::AUTO)
    end

    sig { returns(Arranging::Solo::Reducer) }
    def reducer
      tune = @tune || :top
      # What was heard in a recording is made for a guitar before it gets here.
      most = Grading::Demand.new(song).ceiling if @source.heard && tune == :line
      unless tune == :found
        return Arranging::Solo::Reducer.new(song, title: @source.title, tune:, pickup: @pickup, most:)
      end

      Arranging::Solo::Reducer.new(Voices::FoundTune.split(song), title: @source.title, tune: :line, pickup: @pickup)
    end

    # Leaves notes out until the tab is under the ceiling, if there is one.
    sig { params(tab: Tabs::Tab).returns(Tabs::Tab) }
    def eased(tab)
      ceiling = @difficulty or return tab
      @highlights = @wanted || [Arranging::Simplifying::Climax.new(tab).measures].compact
      simplifier = Arranging::Simplifying::Simplifier.new(
        tab,
        ceiling:,
        highlights: @highlights,
        keep_height: keep_height?
      )
      easier = simplifier.call
      @easy_enough = simplifier.strain(easier).round <= ceiling
      @slower = simplifier.tempo_for(easier) unless @easy_enough
      @draft = note_highlights(@draft) if @draft
      easier
    end

    # Adds what was found to the plan, so that a person can change it.
    sig { params(draft: String).returns(String) }
    def note_highlights(draft)
      places = @highlights.map { |numbers| Arranging::Piano::Plan.place_of(numbers) }
      draft + YAML.dump("highlights" => places).delete_prefix("---\n")
    end

    # Whoever arranges a tune doesn't play trills that are written out. They go first, since the strokes of a trill
    # run on into a chord that is rolled after it.
    sig { returns(Songs::Midi::Song) }
    def song
      @song ||= T.let(
        @tune ? Voices::Rolls.new(Voices::Trills.new(@source.song).call).call : @source.song,
        T.nilable(Songs::Midi::Song)
      )
    end

    # A tune that was put in its octave on purpose stays there.
    sig { returns(T::Boolean) }
    def keep_height? = %i[line found].include?(@tune)

    # Nil if no hand can play what the draft asks for.
    sig { returns(T.nilable(Tabs::Tab)) }
    def arranged
      text = Arranging::Piano::PlanDraft
        .new(song, title: @source.title, pickup: @pickup, difficulty: @difficulty)
        .to_s
      tab = follow(Arranging::Piano::Plan.parse(text))
      @draft = text
      tab
    rescue Error
      nil
    end

    sig { params(plan: Arranging::Piano::Plan).returns(Tabs::Tab) }
    def follow(plan) = Arranging::Piano::Arranger.new(song, plan:, title: @source.title).call

    sig { returns(Tabs::Tab) }
    def as_written
      Arranging::Converter.call(
        song,
        title: @source.title,
        tuning: @tuning,
        transpose: own_key? ? usual_shift : T.must(@transpose),
        capo: @capo,
        pickup: @pickup,
        octaves: !@source.heard
      )
    end

    # Whether it is tried in its own key. Before looking for a tune it is, though any key would do, because
    # guitar music suits the key it is in.
    sig { returns(T::Boolean) }
    def own_key? = @transpose.nil? || (@tune == :found && @transpose == Arranging::Converter::AUTO)

    # Guitar music is written an octave above where it sounds, and some files keep the
    # written pitch. Few guitar pieces never go below the open fourth string.
    sig { returns(Integer) }
    def usual_shift
      high = song.notes.all? { |_, _, pitch| pitch > Guitar::OPEN_D }
      high && !@source.heard ? -OCTAVE : 0
    end

    # Whether nearly every note is where it was written, though it may be piano music on one track.
    sig { params(tab: Tabs::Tab).returns(T::Boolean) }
    def for_guitar?(tab)
      result = tab.result
      result.dropped.size + result.octaved.size <= MOST_LOST * tab.note_count && reachable?(tab)
    end

    # Music on a single track can't be split between two hands, so it stays as it is.
    sig { params(tab: Tabs::Tab).returns(T::Boolean) }
    def fits?(tab)
      return true if song.tracks.count(&:any?) < 2

      tab.result.dropped.size <= MOST_LOST * tab.note_count && reachable?(tab)
    end

    sig { params(tab: Tabs::Tab).returns(T::Boolean) }
    def reachable?(tab)
      high = tab.steps.count { |step| (step.shape.frets.max || 0) > Guitar::NECK_JOINT }
      high <= MOST_HIGH * tab.steps.size
    end
  end

  # A guitar tab from any music: a file or a web address in, a Tabs::Tab out.
  sig { params(name: String).returns(Tabs::Tab) }
  def self.tab(name) = Maker.new(Source.open(name)).tab
end
