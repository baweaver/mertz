# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    # A wrong note in the MIDI. skip leaves the first few notes with that name alone.
    class Fix < T::Struct
      const :measure, Integer

      # A note name, such as "D3".
      const :from, String
      const :to, String
      const :skip, Integer, default: 0
    end

    # MIDI in, fingered Tab out.
    class Converter
      extend T::Sig

      # Try the usual tunings or every key.
      AUTO = "auto"

      # Notes that standard tuning can't reach.
      DROP_D_ONLY = T.let([38, 39].freeze, T::Array[Integer])
      SHIFTS = T.let(-5..7, T::Range[Integer])

      # A quicker, rougher search.
      TRIAL_BEAM = 8

      # music is the contents of a MIDI file, or a song that has been read already.
      # pins plays a measure in a hand position, or keeps its notes in their own
      # octave: { 2 => 1, 5 => Constraints::WRITTEN }. max_span is the widest reach of the
      # hand in millimeters. octaves allows notes to change octave when that keeps the hand in place.
      T::Sig::WithoutRuntime.sig do
        params(
          music: T.any(String, Songs::Midi::Song),
          title: String,
          tuning: String,
          transpose: T.any(Integer, String),
          capo: Integer,
          pins: T::Hash[Integer, T.any(Integer, Symbol)],
          fixes: T::Array[Fix],
          hand: Guitar::Hand,
          max_span: Integer,
          octaves: T::Boolean
        )
          .returns(Tabs::Tab)
      end
      def self.call(
        music,
        title:,
        tuning: AUTO,
        transpose: 0,
        capo: 0,
        pins: {},
        fixes: [],
        hand: Guitar::Hand.fitted,
        max_span: Guitar::Hand::MAX_SPAN,
        octaves: true
      )
        song = music.is_a?(Songs::Midi::Song) ? music : Songs::Midi.read(music)
        converter = new(song, title:, capo:, fixes:, hand:, max_span:, octaves:)
        tuning, shift = converter.best_setting(tuning:, transpose:)
        converter.tab(
          tuning:,
          transpose: shift,
          constraints: Guitar::Constraints.new(pins:, measures: converter.measures)
        )
      end

      T::Sig::WithoutRuntime.sig { returns(T::Array[Songs::Measure]) }
      attr_reader :measures

      # beginnings is for whoever fingers versions of the same music, one after the other.
      T::Sig::WithoutRuntime.sig do
        params(
          song: Songs::Midi::Song,
          title: String,
          capo: Integer,
          fixes: T::Array[Fix],
          hand: Guitar::Hand,
          max_span: Integer,
          octaves: T::Boolean,
          beginnings: T.nilable(Guitar::Beginnings)
        )
          .void
      end
      def initialize(
        song,
        title:,
        capo: 0,
        fixes: [],
        hand: Guitar::Hand.fitted,
        max_span: Guitar::Hand::MAX_SPAN,
        octaves: true,
        beginnings: nil
      )
        check_capo(capo)
        @song = song
        @title = title
        @capo = capo
        @hand = hand
        @max_span = max_span
        @octaves = octaves
        @beginnings = beginnings
        notes, grids = song.quantised
        @grids = T.let(grids, Songs::Grids)
        @measures = T.let(song.measures(finish: T.must(notes.map { |_, stop, _| stop }.max)), T::Array[Songs::Measure])
        @notes = T.let(corrected(notes, fixes:), T::Array[Span])
        @corrected = T.let(notes.zip(@notes).count { |before, after| before != after }, Integer)
        @clock = T.let(Songs::Clock.new(song.tempos), Songs::Clock)
      end

      # markings are the song's own dynamics unless others are given. bpm replaces the
      # song's tempos, and shed counts the notes left out on purpose. The fingering is always solved at the
      # song's own. beam is how many ways to finger it to keep in mind.
      T::Sig::WithoutRuntime.sig do
        params(
          tuning: String,
          transpose: Integer,
          constraints: Guitar::Constraints,
          markings: T.nilable(Tabs::Markings),
          bpm: T.nilable(Integer),
          shed: Integer,
          beam: Integer
        )
          .returns(Tabs::Tab)
      end
      def tab(
        tuning:,
        transpose: 0,
        constraints: Guitar::Constraints.new,
        markings: nil,
        bpm: nil,
        shed: 0,
        beam: Guitar::Solver::BEAM
      )
        clock = bpm ? Songs::Clock.new([[0, bpm.to_f]]) : @clock
        Tabs::Tab
          .new(
            title: @title.tr("_", " "),
            result: solver(tuning:, transpose:, beam:, constraints:).solve(@notes),
            measures: @measures,
            grids: @grids,
            markings: markings || printed(transpose),
            clock:,
            key: Theory::Semitones.transposed_key(T.must(@song.keys.first).last, by: transpose),
            note_count: @notes.size,
            shed:,
            corrected: @corrected
          )
          .then { |tab| @song.slurs.empty? ? tab : tab.slurred }
      end

      # Ranks tunings and keys with a quick search.
      T::Sig::WithoutRuntime.sig {
        params(tuning: String, transpose: T.any(Integer, String)).returns([String, Integer])
      }
      def best_setting(tuning:, transpose:)
        shifts = transpose.is_a?(Integer) ? [transpose] : SHIFTS.to_a
        tunings = if tuning == AUTO
          usual_tunings(shift: transpose.is_a?(Integer) ? transpose : 0)
        else
          [tuning]
        end

        settings = tunings.product(shifts)
        return T.must(settings.first) if settings.one?

        T.must(
          settings.min_by { |name, shift|
            solver(tuning: name, transpose: shift, beam: TRIAL_BEAM).solve(@notes).score
          }
        )
      end

      private

      T::Sig::WithoutRuntime.sig { params(capo: Integer).void }
      def check_capo(capo)
        return if (0...Guitar::Hand::MAX_FRET).cover?(capo)

        raise Error, "a capo goes on a fret up to #{Guitar::Hand::MAX_FRET - 1}, or 0 for none"
      end

      # The dynamics, words and slurs that came with the song.
      T::Sig::WithoutRuntime.sig { params(transpose: Integer).returns(Tabs::Markings) }
      def printed(transpose)
        Tabs::Markings.new(cues: @song.cues, slurs: slurs(transpose))
      end

      # Hammer-ons and pull-offs that the song came with.
      T::Sig::WithoutRuntime.sig { params(transpose: Integer).returns(T::Set[Strike]) }
      def slurs(transpose) = @song.slurs.to_set { |tick, pitch| [tick, pitch + transpose] }

      T::Sig::WithoutRuntime.sig do
        params(tuning: String, transpose: Integer, beam: Integer, constraints: Guitar::Constraints)
          .returns(Guitar::Solver)
      end
      def solver(tuning:, transpose:, beam: Guitar::Solver::BEAM, constraints: Guitar::Constraints.new)
        Guitar::Solver.new(
          clock: @clock,
          tuning:,
          capo: @capo,
          transpose:,
          beam:,
          constraints: @song.slurs.empty? ? constraints : constraints.with(slurs: slurs(transpose)),
          hand: @hand,
          max_span: @max_span,
          octaves: @octaves,
          beginnings: @beginnings || Guitar::Beginnings.new
        )
      end

      T::Sig::WithoutRuntime.sig { params(shift: Integer).returns(T::Array[String]) }
      def usual_tunings(shift:)
        low = @notes.any? { |_, _, pitch| DROP_D_ONLY.include?(pitch + shift) }
        low ? %w[standard drop-d] : %w[standard]
      end

      T::Sig::WithoutRuntime.sig { params(notes: T::Array[Span], fixes: T::Array[Fix]).returns(T::Array[Span]) }
      def corrected(notes, fixes:)
        fixes.reduce(notes) do |current, fix|
          measure = @measures.find { |candidate| candidate.number == fix.measure } or
            raise(Error, "There is no measure #{fix.measure} to correct")
          wrong = current
            .select { |start, _, pitch|
              measure.include?(start) &&
                Theory::Semitones.note_name(pitch) == fix.from
            }
            .drop(fix.skip)
          target = Theory::Pitch.parse(fix.to).midi
          current.map { |note| wrong.include?(note) ? [note[0], note[1], target] : note }
        end
      end
    end
  end
end
