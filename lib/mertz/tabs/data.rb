# typed: strict
# frozen_string_literal: true

require "json"

module Mertz
  module Tabs
    # A tab as JSON, for a web page or another program that draws or plays it. Times are in
    # ticks, and BEAT of them make a quarter note. Strings count from 0, the lowest.
    class Data
      extend T::Sig

      # So that a grade just under a limit doesn't round to it.
      GRADE_DIGITS = 2

      Data = T.type_alias { T::Hash[Symbol, T.untyped] }

      T::Sig::WithoutRuntime.sig { params(tab: Tab).void }
      def initialize(tab)
        @tab = tab
      end

      T::Sig::WithoutRuntime.sig { returns(String) }
      def to_s = JSON.generate(to_h)

      T::Sig::WithoutRuntime.sig { returns(Data) }
      def to_h = {**facts, effort:, shape:, insights:, **music}

      # What a player shapes it by: its character, and the ticks where its phrases start. Without a
      # tune, it is the highest notes that breathe.
      T::Sig::WithoutRuntime.sig { returns(Data) }
      def shape
        lead = @tab.markings.lead
        tune = @tab.steps.filter_map { |step|
          pitch = lead.empty? ? step.ends.keys.max : lead[step.tick]
          [step.tick, step.ends.fetch(pitch, step.tick), pitch] if pitch
        }
        {character: Songs::Character.of(@tab).name, phrases: Voices::Breaths.new(tune, measures: @tab.measures).starts}
      end

      # Everything that says how hard the tab is, and how musical.
      T::Sig::WithoutRuntime.sig { returns(Data) }
      def effort
        grade = @tab.grade
        {
          hands: grade.strain.round(1),
          grade: Grading::Abrsm.estimate(@tab).round(GRADE_DIGITS),
          notes: @tab.steps.sum { |step| step.shape.pitches.size },
          learn: Grading::Learning.new(@tab).notes.round,
          speed: grade.speed.round(1),
          barres: grade.barres.round(2),
          highest: @tab.steps.flat_map { |step| step.shape.frets }.max || 0,
          musicality: musicality,
          bars: bars,
          **haste
        }
      end

      # What a left hand may not get through in time, however easy the rest is: how many moves come too soon, and
      # the passage with the most new grips in a row, both by the second. It is nil if no chord needs one in a hurry.
      T::Sig::WithoutRuntime.sig { returns(Data) }
      def haste
        passage = Guitar::Grips.new(@tab.steps, clock: @tab.clock).busiest
        {
          hurried: Guitar::Haste.of(@tab).size,
          busiest: passage &&
            {
              measures: [passage.start, passage.stop].map { |tick| @tab.measure_at(tick).number },
              grips: passage.grips.fdiv(passage.seconds).round(2),
              moves: passage.moves.fdiv(passage.seconds).round(2),
              over: passage.over?
            }
        }
      end

      private

      T::Sig::WithoutRuntime.sig { returns(Data) }
      def facts
        {
          # What made it, so that anyone can tell an old tab from a new one.
          mertz: VERSION,
          title: @tab.title,
          tuning: @tab.tuning,
          capo: @tab.result.capo,
          key: @tab.key,
          difficulty: @tab.grade.strain.round(1),
          grade: Grading::Abrsm.estimate(@tab).round(GRADE_DIGITS),
          hardest: Grading::Spikes.of(@tab).places.map(&:minmax)
        }
      end

      T::Sig::WithoutRuntime.sig { returns(Data) }
      def musicality
        found = Judging::Musicality.of(@tab)
        # Without a tune there is nothing to judge.
        found.answers.empty? ? {} : {score: found.score, **found.parts, questions: found.by_question}
      end

      # How hard each measure is for the hands by itself, in order. One without notes is 0.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Float]) }
      def bars
        inside = @tab.steps.group_by { |step| @tab.measure_at(step.tick).number }
        @tab.measures.map { |measure|
          steps = inside[measure.number]
          steps ? @tab.grade_of(steps).strain.round(1).to_f : 0.0
        }
      end

      T::Sig::WithoutRuntime.sig { returns(Data) }
      def insights
        techniques = Teaching::Insights.techniques(@tab).map do |one|
          {
            id: one.id,
            name: one.name,
            share: one.share.round(2),
            places: one.places.map(&:minmax),
            pattern: one.pattern,
            why: one.why,
            practice: one.practice
          }.compact
        end

        {techniques:, ideas: Teaching::Insights.ideas(@tab), plan: Teaching::Insights.plan(@tab)}
      end

      T::Sig::WithoutRuntime.sig { returns(Data) }
      def music
        {
          beat: BEAT,
          tempos: @tab.clock.tempos.map { |tick, bpm| [tick.round, bpm.round(1)] },
          measures: @tab.measures.map { |measure| measure(measure) },
          cues: @tab.markings.cues.map { |cue| cue(cue) },
          steps: @tab.steps.map { |step| step(step) }
        }
      end

      T::Sig::WithoutRuntime.sig { params(cue: Cue).returns(Data) }
      def cue(cue)
        {at: cue.tick, words: cue.words, dynamic: cue.dynamic, hairpin: cue.hairpin}.compact
      end

      T::Sig::WithoutRuntime.sig { params(measure: Songs::Measure).returns(Data) }
      def measure(measure)
        {number: measure.number, start: measure.start, stop: measure.stop, meter: measure.meter}
      end

      T::Sig::WithoutRuntime.sig { params(step: Guitar::Step).returns(Data) }
      def step(step) = {at: step.tick, notes: step.shape.places.map { |place| note(place, step:) }}

      # A note with what to print for it, which finger frets it and which one plucks it, or how the left hand slurs into
      # it. The tune is marked where Mertz knows it.
      T::Sig::WithoutRuntime.sig { params(place: Guitar::Place, step: Guitar::Step).returns(Data) }
      def note(place, step:)
        pitch, string, fret = place
        tick, pluck = step.tick, @tab.plucks[step.tick]
        {
          string:,
          fret:,
          pitch:,
          stop: step.ends.fetch(pitch),
          label: (@tab.fret_label(place, tick:) if @tab.harmonic?(place, tick:)),
          finger: step.shape.fingers[string],
          pluck: (pluck.finger(string) if pluck && pluck.grasp.key?(string)),
          slur: @tab.slur(place, tick:),
          tune: (true if @tab.markings.lead[tick] == pitch)
        }.compact
      end
    end
  end
end
