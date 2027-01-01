# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Simplifying
      # Gives chords their third back where the hand is there already.
      #
      # The third tells major from minor. What makes a version easier only knows that a note is in the middle of a chord,
      # so a third goes as readily as a fifth. This looks for beats that lost theirs, and plays it on a free string, open
      # or under a finger that has nothing else to do, with one of the notes that are struck there anyway.
      class Thirds
        extend T::Sig

        # The most notes that a hand plucks at once.
        PLUCKED = 4

        # Semitones that a low one stays above the bass, so that it doesn't growl.
        CLEAR = 7

        # What a grip with one more finger may cost. Hard ones begin at 6.
        EASY = 4.0

        # How much harder the whole may get.
        HARDER = 0.2

        # notes are those of the music, at the pitch of the tab.
        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, notes: T::Array[Span]).void }
        def initialize(tab, notes:)
          @tab = tab
          @notes = notes
          @open = T.let(Guitar::Fretboard.parse_tuning(tab.result.tuning), T::Array[Integer])
        end

        # The tab with as many of them as don't make it harder: all, or only those on open strings, or none.
        T::Sig::WithoutRuntime.sig { returns(Tabs::Tab) }
        def call
          return @tab unless @tab.result.capo.zero?

          [true, false].each do |fretted|
            found = added(fretted:)
            return found if found && no_harder?(found)
          end

          @tab
        end

        private

        T::Sig::WithoutRuntime.sig { params(other: Tabs::Tab).returns(T::Boolean) }
        def no_harder?(other)
          hurried(other) <= hurried(@tab) &&
            other.grade.strain <= @tab.grade.strain +
            HARDER &&
            (Settling.needed?(@tab) || !Settling.needed?(other))
        end

        T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(Integer) }
        def hurried(tab) = Guitar::Haste.of(tab).size

        # Nil if there is nothing to add.
        T::Sig::WithoutRuntime.sig { params(fretted: T::Boolean).returns(T.nilable(Tabs::Tab)) }
        def added(fretted:)
          steps = @tab.steps.dup
          lost.each do |beat, third|
            moments_with(third, beat:).each do |index|
              step = with_third(steps, index:, third:, fretted:) or next
              steps[index] = step
              break
            end
          end

          @tab.replaced(steps) unless steps == @tab.steps
        end

        # Places in the steps, where something is struck while the music has that third.
        T::Sig::WithoutRuntime.sig { params(third: Integer, beat: Integer).returns(T::Array[Integer]) }
        def moments_with(third, beat:)
          sounding = written_in(beat).select { |_, _, pitch| pitch % OCTAVE == third }
          @tab.steps.each_index.select { |index|
            tick = T.must(@tab.steps[index]).tick
            tick / BEAT == beat && sounding.any? { |start, stop, _| start <= tick && stop > tick }
          }
        end

        # Beat => the third that the music has in it and the tab doesn't.
        T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, Integer]) }
        def lost
          here = names_by_beat(@tab.spans)
          names_by_beat(@notes)
            .filter_map { |beat, names|
              third = Theory::Chord.third_in(names)
              [beat, third] if third && here.key?(beat) && !here.fetch(beat).include?(third)
            }
            .to_h
        end

        T::Sig::WithoutRuntime.sig { params(beat: Integer).returns(T::Array[Span]) }
        def written_in(beat)
          @sounding ||= T.let(
            @notes.each_with_object(Hash.new { |all, at| all[at] = [] }) { |span, all|
              (span[0].to_i / BEAT..(span[1].ceil - 1) / BEAT).each { |at| all[at] << span }
            },
            T.nilable(T::Hash[Integer, T::Array[Span]])
          )
          @sounding.fetch(beat, [])
        end

        # The names of what sounds in each beat, the lowest first.
        T::Sig::WithoutRuntime.sig { params(notes: T::Array[Span]).returns(T::Hash[Integer, T::Array[Integer]]) }
        def names_by_beat(notes)
          beats = T.let(Hash.new { |all, beat| all[beat] = [] }, T::Hash[Integer, T::Array[Integer]])
          notes.each { |start, stop, pitch|
            (start.to_i / BEAT..(stop.ceil - 1) / BEAT).each { |beat| T.must(beats[beat]) << pitch }
          }
          beats.transform_values { |pitches| pitches.sort.map { |pitch| pitch % OCTAVE }.uniq }
        end

        T::Sig::WithoutRuntime.sig {
          params(steps: T::Array[Guitar::Step], index: Integer, third: Integer, fretted: T::Boolean)
            .returns(T.nilable(Guitar::Step))
        }
        def with_third(steps, index:, third:, fretted:)
          step = steps.fetch(index)
          return if step.shape.places.size >= PLUCKED

          ringing = ringing_at(steps, index:)
          place = free_places(step, ringing:, third:)
            .select { |_, _, fret| fret.zero? || fretted }
            .min_by { |pitch, _, fret| [fret.zero? ? 0 : 1, -pitch] } or
            return
          shape = Guitar::Hand.yardstick.finger([*step.shape.places, place].sort, usual: true) or return
          return if place.last.positive? && shape.cost > EASY

          stop = stop_of(place, steps:, index:)
          Guitar::Step.new(tick: step.tick, ends: {**step.ends, place.first => stop}, shape:, cost: step.cost)
        end

        # Between the tune and the bass, on a string that nothing sounds on, where the hand can hold all of it.
        T::Sig::WithoutRuntime.sig {
          params(step: Guitar::Step, ringing: T::Array[Guitar::Place], third: Integer)
            .returns(T::Array[Guitar::Place])
        }
        def free_places(step, ringing:, third:)
          held = [*step.shape.places, *ringing]
          strings = @open.each_index.to_a - held.map { |_, string, _| string }
          hand = step.shape.frets.select(&:positive?)
          strings
            .product(pitches_between(held.map(&:first), name: third))
            .map { |string, pitch| [pitch, string, pitch - @open.fetch(string)] }
            .select { |place|
              under?(place.last, hand:) && Guitar::Hand.yardstick.finger([*held, place].sort, usual: true)
            }
        end

        T::Sig::WithoutRuntime.sig { params(held: T::Array[Integer], name: Integer).returns(T::Array[Integer]) }
        def pitches_between(held, name:)
          low, high = T.must(held.min), T.must(held.max)
          (low + 1...high).select { |pitch|
            pitch % OCTAVE == name && (pitch >= Solo::Support::CLEAR || pitch >= low + CLEAR)
          }
        end

        # Whether the string is open, or a finger is over it already.
        T::Sig::WithoutRuntime.sig { params(fret: Integer, hand: T::Array[Integer]).returns(T::Boolean) }
        def under?(fret, hand:)
          return fret.zero? if hand.empty? || !fret.positive?

          fret.between?(T.must(hand.max) - Finishing::Ringing::REACH, T.must(hand.min) + Finishing::Ringing::REACH)
        end

        # What was struck before and is still held or rings.
        T::Sig::WithoutRuntime.sig {
          params(steps: T::Array[Guitar::Step], index: Integer).returns(T::Array[Guitar::Place])
        }
        def ringing_at(steps, index:)
          tick = steps.fetch(index).tick
          taken = steps.fetch(index).shape.strings
          steps[[index - LOOK_BACK, 0].max...index].to_a.reverse.flat_map { |before|
            before.shape.places.select { |pitch, string, _|
              next false if taken.include?(string)

              taken |= [string]
              before.ends.fetch(pitch) > tick
            }
          }
        end

        # A finger lifts when the next note comes. An open string rings until it is needed, or the beat is over.
        T::Sig::WithoutRuntime.sig {
          params(place: Guitar::Place, steps: T::Array[Guitar::Step], index: Integer).returns(Integer)
        }
        def stop_of(place, steps:, index:)
          tick = steps.fetch(index).tick
          over = (tick / BEAT + 1) * BEAT
          later = steps.drop(index + 1).take_while { |step| step.tick < over }
          ends = place.last.zero? ? later.find { |step| step.shape.strings.include?(place[1]) } : later.first
          ends&.tick || over
        end

        # Steps to look back for what still sounds. A measure of sixteenths has as many.
        LOOK_BACK = 16
      end
    end
  end
end
