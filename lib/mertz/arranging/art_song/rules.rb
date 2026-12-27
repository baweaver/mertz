# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module ArtSong
      # A part being worked on: its notes, the tune, the notes that must keep their
      # octave (keep), and those the solver may leave out at a price (soft).
      class Draft < T::Struct
        extend T::Sig

        prop :notes, T::Array[Span]
        prop :melody, T::Set[Strike], factory: -> { Set.new }
        prop :keep, T::Set[Strike], factory: -> { Set.new }

        # Notes that may be left out, and what that costs.
        prop :soft, T::Hash[Strike, Integer], factory: -> { {} }
        prop :arpeggios, T::Set[Strike], factory: -> { Set.new }
        prop :harmonics, T::Set[Strike], factory: -> { Set.new }

        # Chords chosen by hand: tick => [[string, fret], ...]
        const :exact, T::Hash[Integer, T::Array[[Integer, Integer]]], factory: -> { {} }

        # What the piano does in each measure.
        const :plan, T::Hash[Integer, String], factory: -> { {} }

        sig { params(tick: Integer, pitch: Integer).returns(T::Boolean) }
        def tune?(tick, pitch:) = melody.include?([tick, pitch])

        # The soft notes with this price, which tells what kind they are.
        sig { params(price: Integer).returns(T::Set[Strike]) }
        def priced(price) = soft.select { |_, other| other == price }.keys.to_set

        # Pitch => when it stops, for the notes struck at a moment.
        sig { params(tick: Integer).returns(T::Hash[Integer, Integer]) }
        def stops_at(tick)
          struck = notes.select { |start, _, _| start == tick }
          struck.to_h { |_, stop, pitch| [pitch, stop] }
        end

        # Puts other notes in place of everything struck at a moment. stops says when
        # each pitch ends.
        sig { params(tick: Integer, stops: T::Hash[Integer, Integer]).void }
        def replace(tick, stops:)
          others = notes.reject { |start, _, _| start == tick }
          self.notes = others + stops.map { |pitch, stop| [tick, stop, pitch] }
          self.soft = soft.reject { |(start, _), _| start == tick }
          self.keep = keep.reject { |start, _| start == tick }.to_set |
            stops.keys.map { |pitch| [tick, pitch] }
        end

        # Tells what else depends on a note that its pitch has changed.
        sig { params(tick: Integer, from: Integer, to: Integer).void }
        def move(tick, from:, to:)
          kept = keep.include?([tick, from])
          price = soft[[tick, from]]
          drop(tick, pitch: from)
          keep << [tick, to] if kept
          soft[[tick, to]] = price if price
        end

        sig { params(tick: Integer, pitch: Integer).void }
        def drop(tick, pitch:)
          keep.delete([tick, pitch])
          soft.delete([tick, pitch])
        end
      end

      # Corrections to the harmony and the bass of a draft.
      class Rules
        extend T::Sig

        # B4, the seventh fret of the top string
        HIGH_TUNE = 71

        # Notes below this can be a bass.
        BASS_CEILING = 56

        # E3
        HIGHEST_NEW_BASS = 52

        # In semitones.
        ROOM_ABOVE_BASS = 5

        # A note this much early still belongs to its beat.
        GRACE = T.let(BEAT / 4, Integer)

        # In measures.
        SHORTEST_BELL = 3

        # Anything lower would blur the bell.
        LOWEST_WITH_BELL = Guitar::OPEN_A

        sig { params(reduction: Reduction, tuning: T::Array[Integer]).void }
        def initialize(reduction:, tuning:)
          @score = T.let((reduction.voice + reduction.right + reduction.left).sort, T::Array[Span])
          @left = T.let(reduction.left, T::Array[Span])
          @tuning = tuning
          @lowest_string = T.let(T.must(tuning.first), Integer)
          @chords = T.let({}, T::Hash[Integer, T::Array[Integer]])
        end

        # Pitch classes the score sounds at a tick.
        sig { params(tick: Integer).returns(T::Array[Integer]) }
        def chord(tick)
          @chords[tick] ||= sounding(@score, tick:).map { |pitch| pitch % OCTAVE }.uniq
        end

        # Every note that is not the tune has to belong to the chord sounding at that
        # moment. A bass note that doesn't moves to the piano's own bass note, or the
        # nearest chord tone. Anything else goes. Says how many moved and went.
        sig { params(draft: Draft).returns(String) }
        def stay_in_harmony(draft)
          moved = gone = 0
          notes = draft.notes.group_by(&:first).sort.flat_map do |tick, here|
            good, wrong = here.partition { |_, _, pitch|
              draft.tune?(tick, pitch:) || chord(tick).include?(pitch % OCTAVE)
            }
            wrong.each do |_, stop, pitch|
              target = new_bass(tick, instead_of: pitch, under: good) if bass?(pitch, among: here)
              target ? moved += 1 : gone += 1
              good << [tick, stop, target] if target
              correct(draft, tick:, from: pitch, to: target)
            end

            good
          end

          draft.notes = notes.uniq.sort
          "#{moved} bass notes moved, #{gone} notes removed"
        end

        sig { params(pitch: Integer, among: T::Array[Span]).returns(T::Boolean) }
        def bass?(pitch, among:) = pitch < BASS_CEILING && pitch == among.map(&:last).min

        # Moves a note in the draft, or drops it if there is nowhere to go.
        sig { params(draft: Draft, tick: Integer, from: Integer, to: T.nilable(Integer)).void }
        def correct(draft, tick:, from:, to:)
          to ? draft.move(tick, from:, to:) : draft.drop(tick, pitch: from)
        end

        # With the tune high up the neck, a fretted bass ties the hand down: use an
        # open bass string that is in the chord, the piano's own bass first.
        sig { params(draft: Draft).returns(String) }
        def open_bass(draft)
          struck = draft.notes.group_by(&:first)
          moved = 0
          notes = draft.notes.map do |tick, stop, pitch|
            bass = bass?(pitch, among: struck.fetch(tick)) && !draft.tune?(tick, pitch:)
            if bass && !@tuning.include?(pitch) && high_tune?(draft, tick:)
              target = open_string_for(tick, instead_of: pitch)
            end

            next [tick, stop, pitch] unless target

            draft.move(tick, from: pitch, to: target)
            moved += 1
            [tick, stop, target]
          end

          draft.notes = notes.uniq.sort
          "#{moved} basses moved to open strings"
        end

        sig { params(draft: Draft, tick: Integer).returns(T::Boolean) }
        def high_tune?(draft, tick:)
          draft.melody.any? { |start, pitch| start == tick && pitch >= HIGH_TUNE }
        end

        # Under a closing solo, tolls the lowest open string on beats 1 and 3, if it is
        # the keynote. In the second half of the ending the notes around it thin out
        # until it rings alone.
        sig { params(draft: Draft).returns(String) }
        def toll(draft)
          first, last = ending(draft)
          return "no bell" if last - first < SHORTEST_BELL || !ends_on_lowest_string?(last)

          strokes = (first * BAR...last * BAR).step(HALF).to_a
          alone = (first + last + 1) / 2
          # Between strokes only the tune plays; on a stroke the bell is the only bass.
          kept = draft.notes.select do |start, _, pitch|
            outside = start < first * BAR || start >= last * BAR
            with_bell = strokes.include?(start) && pitch >= LOWEST_WITH_BELL && start < alone * BAR
            outside || with_bell || draft.tune?(start, pitch:)
          end

          ring(draft, strokes:, over: kept)
          "bell in measures #{first + 1}-#{last}, thinning from #{alone + 1}"
        end

        # The closing solo, as the measure it starts in and the one after it. The final
        # chord is left out.
        sig { params(draft: Draft).returns([Integer, Integer]) }
        def ending(draft)
          finish = T.must(draft.notes.map { |_, stop, _| stop }.max).fdiv(BAR).ceil
          first = finish
          first -= 1 while draft.plan[first - 1] == Reduction::PIANO_LEADS
          [first, finish - 1]
        end

        sig { params(draft: Draft, strokes: T::Array[Integer], over: T::Array[Span]).void }
        def ring(draft, strokes:, over:)
          bells = strokes.map { |tick| [tick, @lowest_string] }
          sounding = strokes.map { |tick| [tick, tick + HALF, @lowest_string] }
          draft.notes = (over + sounding).uniq.sort
          draft.keep &= draft.notes.map { |start, _, pitch| [start, pitch] }
          draft.keep |= bells
          bells.each { |bell| draft.soft.delete(bell) }
        end

        # Added notes that sound a semitone, or a minor ninth, from another note still
        # ringing, up to two beats old. The later one gives way, then the higher. safe
        # notes never do.
        sig { params(steps: T::Array[Guitar::Step], safe: T::Set[Strike]).returns(T::Set[Strike]) }
        def self.clashes(steps, safe:)
          clashing = T.let(Set.new, T::Set[Strike])
          ringing = T.let([], T::Array[Span])
          steps.each do |step|
            tick = step.tick
            ringing = ringing.select { |start, stop, _| stop > tick && start > tick - HALF }
            struck = step.shape.pitches.map { |pitch| [tick, step.ends.fetch(pitch), pitch] }
            struck.product(ringing + struck).each do |one, other|
              spare = later_of(one, other, safe:) if Theory::Semitones.grinds?(one.last, other.last)
              clashing << spare if spare
            end

            ringing += struck
          end

          clashing
        end

        # Which of two notes gives way, or nil if both are safe.
        sig do
          params(one: Span, other: Span, safe: T::Set[Strike]).returns(T.nilable(Strike))
        end
        def self.later_of(one, other, safe:)
          strikes = [one, other].map { |start, _, pitch| [start, pitch] }
          strikes.reject { |note| safe.include?(note) }.max
        end

        private

        # The pitches a part sounds at a tick. A chord counts for at least a beat, and
        # through any silence after it.
        sig { params(part: T::Array[Span], tick: Integer).returns(T::Array[Integer]) }
        def sounding(part, tick:)
          now = part.select { |start, stop, _|
            start < tick +
              GRACE &&
              [stop, start + BEAT].max > tick -
              GRACE
          }
          if now.empty?
            last = part.map(&:first).select { |start| start <= tick }.max or return []
            now = part.select { |start, _, _| start.between?(last - BEAT, tick) }
          end

          now.map(&:last)
        end

        # The pitch class of the piano's own bass.
        sig { params(tick: Integer).returns(T.nilable(Integer)) }
        def root_at(tick)
          lowest = sounding(@left, tick:).min
          lowest % OCTAVE if lowest
        end

        # A bass note in the chord, near the wrong one and clear of the notes above.
        sig do
          params(
            tick: Integer,
            instead_of: Integer,
            under: T::Array[Span]
          )
            .returns(T.nilable(Integer))
        end
        def new_bass(tick, instead_of:, under:)
          ceiling = [HIGHEST_NEW_BASS, *under.map { |_, _, pitch| pitch - ROOM_ABOVE_BASS }].min
          choices = (@lowest_string..ceiling).select { |pitch| chord(tick).include?(pitch % OCTAVE) }
          rooted = choices.select { |pitch| pitch % OCTAVE == root_at(tick) }
          (rooted.empty? ? choices : rooted).min_by { |pitch| [(pitch - instead_of).abs, pitch] }
        end

        # An open bass string in the chord, the root if there is one.
        sig { params(tick: Integer, instead_of: Integer).returns(T.nilable(Integer)) }
        def open_string_for(tick, instead_of:)
          root = root_at(tick) || instead_of % OCTAVE
          opens = @tuning.first(Guitar::Hand::BASS_STRINGS).select { |string|
            chord(tick).include?(string % OCTAVE)
          }
          opens.min_by { |string| [string % OCTAVE == root ? 0 : 1, (string - instead_of).abs] }
        end

        # Whether the lowest note of the last measure is the note of the lowest string.
        sig { params(last: Integer).returns(T::Boolean) }
        def ends_on_lowest_string?(last)
          keynote = @score.select { |start, _, _| start >= last * BAR }.map(&:last).min
          !keynote.nil? && keynote % OCTAVE == @lowest_string % OCTAVE
        end
      end
    end
  end
end
