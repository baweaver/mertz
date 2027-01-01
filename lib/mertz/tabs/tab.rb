# typed: strict
# frozen_string_literal: true

module Mertz
  module Tabs
    # Something to print over a moment: a dynamic, words, or a hairpin that opens or closes.
    class Cue < T::Struct
      const :tick, Integer
      const :dynamic, T.nilable(String)
      const :words, T.nilable(String)
      const :hairpin, T.nilable(String)
    end

    # What a tab says beyond its notes. lead is the tune, written in a voice of its
    # own so it can be held.
    class Markings < T::Struct
      extend T::Sig

      # Tick => pitch.
      const :lead, T::Hash[Integer, Integer], default: {}
      const :cues, T::Array[Cue], default: []

      # Notes of the voices between the tune and the bass, which are worth more than a filled chord.
      const :lines, T::Set[Strike], factory: -> { Set.new }

      # Notes that belong to the figure of the tune, and go when it goes.
      const :figure, T::Set[Strike], factory: -> { Set.new }

      # What goes on high over the tune.
      const :over, T::Set[Strike], factory: -> { Set.new }
      const :harmonics, T::Set[Strike], factory: -> { Set.new }

      # Notes that the left hand sounds without a pluck, as hammer-ons and pull-offs.
      const :slurs, T::Set[Strike], factory: -> { Set.new }

      # The fingers that play tremolo.
      const :tremolo, String, default: "pami"

      T::Sig::WithoutRuntime.sig { returns(T::Array[Songs::Dynamics::Change]) }
      def dynamics = cues.filter_map { |cue| cue.dynamic&.then { |name| [cue.tick, name] } }

      T::Sig::WithoutRuntime.sig { returns(T::Array[[Integer, String]]) }
      def words = cues.filter_map { |cue| cue.words&.then { |said| [cue.tick, said] } }

      T::Sig::WithoutRuntime.sig { returns(T::Array[Songs::Loudness::Hairpin]) }
      def hairpins = cues.filter_map { |cue| cue.hairpin&.then { |name| [cue.tick, name] } }

      # The same with some of it replaced.
      T::Sig::WithoutRuntime.sig {
        params(lead: T::Hash[Integer, Integer], harmonics: T::Set[Strike], tremolo: String, slurs: T::Set[Strike])
          .returns(Markings)
      }
      def but(lead: self.lead(), harmonics: self.harmonics(), tremolo: self.tremolo(), slurs: self.slurs())
        Markings.new(lead:, cues:, lines:, figure:, over:, harmonics:, tremolo:, slurs:)
      end
    end

    # A finished tab.
    class Tab < T::Struct
      extend T::Sig

      HAMMER_ON = "hammer-on"
      PULL_OFF = "pull-off"

      const :title, String

      # Who wrote the music, if its file says so.
      const :composer, T.nilable(String)
      const :result, Guitar::Solver::Result
      const :measures, T::Array[Songs::Measure]
      const :clock, Songs::Clock

      # The key signature in sharps, or minus flats.
      const :key, Integer

      # The grid that the notes of each beat are on.
      const :grids, Songs::Grids
      const :markings, Markings
      const :note_count, Integer

      # Notes that were left out to make it easier.
      const :shed, Integer, default: 0

      # Notes that differ from the MIDI on purpose.
      const :corrected, Integer

      # What is left of the song, if this is an arrangement of it.
      const :kept, T.nilable(Kept)

      T::Sig::WithoutRuntime.sig { returns(T::Array[Guitar::Step]) }
      def steps = result.steps

      T::Sig::WithoutRuntime.sig { returns(T::Array[Integer]) }
      def tuning = Guitar::Fretboard.parse_tuning(result.tuning)

      # Tick => which finger of the plucking hand plays each string.
      T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, Guitar::Plucking::Pluck]) }
      def plucks
        @plucks ||= T.let(
          steps.map(&:tick).zip(plucking).to_h.compact,
          T.nilable(T::Hash[Integer, Guitar::Plucking::Pluck])
        )
      end

      # Tick => the shape that the fretting hand holds.
      T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, Guitar::Hand::Shape]) }
      def shapes
        @shapes ||= T.let(
          steps.to_h { |step| [step.tick, step.shape] },
          T.nilable(T::Hash[Integer, Guitar::Hand::Shape])
        )
      end

      # The same tab with another fingering. usual is how to play figures that come back.
      T::Sig::WithoutRuntime.sig { params(usual: T::Hash[Integer, T::Array[[Integer, Integer]]]).returns(Tab) }
      def fingered(usual: {})
        strikes = spans.to_set { |start, _, pitch| [start, pitch] }
        constraints = Guitar::Constraints.new(held: strikes, tune: markings.lead.to_a.to_set, usual:)
        steps = again(song(spans), constraints:, markings:, title:).steps
        but(result: result.fingered(steps)).slurred
      end

      # The same tab with its quick notes slurred, as far as the hand can. That takes a tune that is known. Other music
      # was written for a guitar, or for a player who knows what to do with it, and only has the slurs that it came with.
      # fingers says whether the fingers are those of the whole piece.
      T::Sig::WithoutRuntime.sig { params(fingers: T::Boolean).returns(Tab) }
      def slurred(fingers: false)
        slurs = if markings.lead.empty?
          Guitar::Slurs.fitting(steps, slurs: markings.slurs, plain: markings.harmonics)
        else
          Guitar::Slurs.in(steps, clock:, measures:, fingers:)
        end

        slurs == markings.slurs ? self : but(result:, markings: markings.but(slurs:))
      end

      # The same tab of music that somebody moved by so many semitones before it was fingered.
      T::Sig::WithoutRuntime.sig { params(by: Integer).returns(Tab) }
      def transposed(by:)
        return self if by == result.transpose

        but(
          result: Guitar::Solver::Result.new(
            tuning: result.tuning,
            capo: result.capo,
            transpose: by,
            steps:,
            dropped: result.dropped,
            moved: result.moved,
            octaved: result.octaved,
            score: result.score
          )
        )
      end

      # The same tab, once it is known what it has of the song that it is an arrangement of.
      T::Sig::WithoutRuntime.sig { params(song: Songs::Midi::Song).returns(Tab) }
      def compared(song) = but(result:, kept: Kept.of(self, song:))

      # The same tab with the name of whoever wrote the music.
      T::Sig::WithoutRuntime.sig { params(composer: T.nilable(String)).returns(Tab) }
      def by(composer) = but(result:, composer:)

      # The same tab with other steps, and whatever else they change.
      T::Sig::WithoutRuntime.sig do
        params(
          steps: T::Array[Guitar::Step],
          lead: T::Hash[Integer, Integer],
          harmonics: T::Set[Strike],
          grids: Songs::Grids,
          tremolo: String
        )
          .returns(Tab)
      end
      def replaced(
        steps,
        lead: markings.lead,
        harmonics: markings.harmonics,
        grids: self.grids(),
        tremolo: markings.tremolo
      )
        slurs = Guitar::Slurs.fitting(steps, slurs: markings.slurs, plain: harmonics)
        but(result: result.fingered(steps), grids:, markings: markings.but(lead:, harmonics:, tremolo:, slurs:))
      end

      # Some of its measures, as a tab of their own.
      T::Sig::WithoutRuntime.sig { params(numbers: T::Range[Integer]).returns(Tab) }
      def excerpt(numbers)
        inside = measures.select { |measure| numbers.cover?(measure.number) }
        from, to = T.must(inside.first).start, T.must(inside.last).stop
        kept = markings_between(from, to)
        strikes = spans.filter_map { |start, _, pitch|
          [start - from, pitch] if start >= from && start < to
        }
        again(
          song(spans).excerpt(from:, to:),
          constraints: Guitar::Constraints.new(held: strikes.to_set, tune: kept.lead.to_a.to_set),
          markings: kept,
          title: "#{title}, measures #{numbers.minmax.join("-")}"
        )
          .transposed(by: result.transpose)
      end

      # Every note, as it sounds.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Span]) }
      def spans
        steps.flat_map { |step| step.ends.map { |pitch, stop| [step.tick, stop, pitch] } }.sort
      end

      # The names of the open strings, low to high.
      T::Sig::WithoutRuntime.sig { returns(T::Array[String]) }
      def string_names = tuning.map { |pitch| T.must(Theory::Semitones.note_name(pitch)[0...-1]) }

      # What comes after the music, such as a word that a file puts at its very end, counts as the last measure.
      T::Sig::WithoutRuntime.sig { params(tick: Integer).returns(Songs::Measure) }
      def measure_at(tick) = measures.bsearch { |measure| measure.stop > tick } || T.must(measures.last)

      # Such as 4/10, or 10/10 with how far beyond it goes.
      T::Sig::WithoutRuntime.sig { returns(String) }
      def difficulty
        beyond = grade.strain.round
        most = Grading::Grade::LEVELS.end
        beyond > most ? "#{level}/#{most}, #{beyond} without the ceiling" : "#{level}/#{most}"
      end

      # The tempos to print a marker for.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Songs::Tempos::Change]) }
      def tempo_marks
        # Some files set another tempo after the music is over.
        finish = T.must(measures.last).stop
        Songs::Tempos.sudden(clock.tempos.select { |tick, _| tick.round < finish })
      end

      # How hard it is, or how hard some of its measures are.
      T::Sig::WithoutRuntime.sig { params(measures: T.nilable(T::Range[Integer])).returns(Grading::Grade) }
      def grade(measures: nil)
        return @grade ||= T.let(grade_of(steps), T.nilable(Grading::Grade)) unless measures

        some = steps.select { |step| measures.cover?(measure_at(step.tick).number) }
        raise Error, "there are no notes in measures #{measures}" if some.empty?

        grade_of(some)
      end

      # How hard some of its moments in a row are.
      T::Sig::WithoutRuntime.sig { params(steps: T::Array[Guitar::Step]).returns(Grading::Grade) }
      def grade_of(steps) = Grading::Grade.for(steps, clock:, slurs: markings.slurs)

      # From 1 (beginner) to 10 (virtuoso).
      T::Sig::WithoutRuntime.sig { returns(Integer) }
      def level = grade.level

      T::Sig::WithoutRuntime.sig { params(place: Guitar::Place, tick: Integer).returns(T::Boolean) }
      def harmonic?(place, tick:) = markings.harmonics.include?([tick, place.first])

      # Slurred note => when the note was struck that it comes from, and where.
      T::Sig::WithoutRuntime.sig { returns(T::Hash[Strike, [Integer, Guitar::Place]]) }
      def slurs
        @slurs ||= T.let(
          Guitar::Slurs.origins(steps, slurs: markings.slurs),
          T.nilable(T::Hash[Strike, [Integer, Guitar::Place]])
        )
      end

      # How the left hand sounds a note from the last one on its string, as MusicXML names it, or nil if it is plucked.
      T::Sig::WithoutRuntime.sig { params(place: Guitar::Place, tick: Integer).returns(T.nilable(String)) }
      def slur(place, tick:)
        _, before = slurs[[tick, place.first]]
        before && (before[2] < place[2] ? HAMMER_ON : PULL_OFF)
      end

      # What to print for a note: a fret, <12> for a harmonic, or 3<15> for an artificial one,
      # with where to touch the string.
      T::Sig::WithoutRuntime.sig { params(place: Guitar::Place, tick: Integer).returns(String) }
      def fret_label(place, tick:)
        fret = place.last
        return fret.to_s unless harmonic?(place, tick:)

        open = T.must(tuning[place[1]])
        artificial = Arranging::Finishing::Harmonics.artificial?(place, open:)
        artificial ? "#{fret}<#{fret + Arranging::Finishing::Harmonics::ARTIFICIAL}>" : "<#{fret}>"
      end

      T::Sig::WithoutRuntime.sig { returns(String) }
      def text = Text.new(self).to_s

      # The notes as a player would sound them, in a MIDI file. They are as loud as somebody would play them, but in strict
      # time, since other programs make a page out of it.
      T::Sig::WithoutRuntime.sig { returns(String) }
      def midi
        performance = Performance.new(self)
        like = song([]).with(dynamics: [markings.dynamics], words: markings.words)
        Songs::Midi.write(spans, like:) { |tick, pitch| performance.velocity(tick, pitch:) }
      end

      # Other notes with the tempos, meters, pickup and key of this tab.
      T::Sig::WithoutRuntime.sig { params(notes: T::Array[Span]).returns(Songs::Midi::Song) }
      def song(notes)
        changes = measures.slice_when { |one, following| one.meter != following.meter }
        meters = changes.filter_map(&:first).map { |measure|
          [measure.start, measure.beats, measure.beat_type]
        }
        opening = T.must(measures.first)
        Songs::Midi::Song.new(
          tracks: [notes],
          tempos: clock.tempos.map { |tick, bpm| [tick.to_f, bpm] },
          meters:,
          pickup: opening.number.zero? ? opening.length : 0,
          origin: grids.origin,
          keys: [[0.0, key]]
        )
      end

      T::Sig::WithoutRuntime.sig { returns(String) }
      def musicxml = Engraver.new(self).to_s

      private

      T::Sig::WithoutRuntime.sig { returns(T::Array[Guitar::Plucking::Pluck]) }
      def plucking
        Guitar::Plucking.new.call(steps, clock:, tremolo: markings.tremolo, slurs: markings.slurs)
      end

      # The same with some of it replaced.
      T::Sig::WithoutRuntime.sig do
        params(
          result: Guitar::Solver::Result,
          grids: Songs::Grids,
          markings: Markings,
          kept: T.nilable(Kept),
          composer: T.nilable(String)
        )
          .returns(Tab)
      end
      def but(result:, grids: self.grids(), markings: self.markings(), kept: self.kept(), composer: self.composer())
        Tab.new(
          title:,
          composer:,
          result:,
          measures:,
          clock:,
          key:,
          grids:,
          markings:,
          note_count:,
          shed:,
          corrected:,
          kept:
        )
      end

      # The markings from one tick to another, counted from the first.
      T::Sig::WithoutRuntime.sig { params(from: Integer, to: Integer).returns(Markings) }
      def markings_between(from, to)
        cues = markings.cues.select { |cue| cue.tick >= from && cue.tick < to }
        lead = markings.lead.select { |tick, _| tick >= from && tick < to }
        lines, slurs = [markings.lines, markings.slurs].map { |strikes| strikes_between(strikes, from, to) }
        Markings.new(
          lead: lead.to_h { |tick, pitch| [tick - from, pitch] },
          lines: T.must(lines),
          slurs: T.must(slurs),
          cues: cues.map { |cue| cue.with(tick: cue.tick - from) }
        )
      end

      T::Sig::WithoutRuntime.sig {
        params(strikes: T::Set[Strike], from: Integer, to: Integer).returns(T::Set[Strike])
      }
      def strikes_between(strikes, from, to)
        strikes.select { |tick, _| tick >= from && tick < to }.to_set { |tick, pitch| [tick - from, pitch] }
      end

      # Other notes, fingered the way this tab is.
      T::Sig::WithoutRuntime.sig do
        params(
          song: Songs::Midi::Song,
          constraints: Guitar::Constraints,
          markings: Markings,
          title: String
        )
          .returns(Tab)
      end
      def again(song, constraints:, markings:, title:)
        # The one that fingered this tab.
        eased = markings.lead.empty? ? Guitar::Hand.yardstick : Guitar::Hand.slurring
        hand = shed.positive? ? eased : Guitar::Hand.fitted
        Arranging::Converter
          .new(song, title:, capo: result.capo, hand:, octaves: false)
          .tab(tuning: result.tuning, constraints:, markings:, shed:)
          .slurred
      end
    end
  end
end
