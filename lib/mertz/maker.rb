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

    # The plan that was drafted for the music, or nil if it needed none.
    sig { returns(T.nilable(String)) }
    attr_reader :draft

    # pickup overrules what the source says.
    sig do
      params(
        source: Source,
        plan: T.nilable(Arranging::Piano::Plan),
        tuning: String,
        transpose: T.nilable(T.any(Integer, String)),
        capo: Integer,
        pickup: T.nilable(Float)
      )
        .void
    end
    def initialize(
      source,
      plan: nil,
      tuning: Arranging::Converter::AUTO,
      transpose: nil,
      capo: 0,
      pickup: nil
    )
      @source = source
      @plan = plan
      @tuning = tuning
      @transpose = transpose
      @capo = capo
      @pickup = T.let(pickup || source.pickup, Float)
      @draft = T.let(nil, T.nilable(String))
    end

    sig { returns(Arranging::Tab) }
    def tab
      return follow(@plan) if @plan

      written = as_written
      fits?(written) ? written : arranged || written
    end

    private

    sig { returns(Arranging::Midi::Song) }
    def song = @source.song

    # Nil if no hand can play what the draft asks for.
    sig { returns(T.nilable(Arranging::Tab)) }
    def arranged
      text = Arranging::Piano::PlanDraft.new(song, title: @source.title, pickup: @pickup).to_s
      tab = follow(Arranging::Piano::Plan.parse(text))
      @draft = text
      tab
    rescue Error
      nil
    end

    sig { params(plan: Arranging::Piano::Plan).returns(Arranging::Tab) }
    def follow(plan) = Arranging::Piano::Arranger.new(song, plan:, title: @source.title).call

    sig { returns(Arranging::Tab) }
    def as_written
      Arranging::Converter.call(
        song,
        title: @source.title,
        tuning: @tuning,
        transpose: @transpose || usual_shift,
        capo: @capo,
        pickup: @pickup,
        octaves: !@source.heard
      )
    end

    # Guitar music is written an octave above where it sounds, and some files keep the
    # written pitch. Few guitar pieces never go below the open fourth string.
    sig { returns(Integer) }
    def usual_shift
      high = song.notes.all? { |_, _, pitch| pitch > Arranging::OPEN_D }
      high && !@source.heard ? -OCTAVE : 0
    end

    # Music on a single track can't be split between two hands, so it stays as it is.
    sig { params(tab: Arranging::Tab).returns(T::Boolean) }
    def fits?(tab)
      return true if song.tracks.count(&:any?) < 2

      steps = tab.steps
      high = steps.count { |step| (step.shape.frets.max || 0) > Arranging::Hand::NECK_JOINT }
      tab.result.dropped.size <= MOST_LOST * tab.note_count && high <= MOST_HIGH * steps.size
    end
  end

  # A guitar tab from any music: a file or a web address in, an Arranging::Tab out.
  sig { params(name: String).returns(Arranging::Tab) }
  def self.tab(name) = Maker.new(Source.open(name)).tab
end
