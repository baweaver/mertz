# typed: strict
# frozen_string_literal: true

# Plants mistakes in the pieces in this folder, and says how many of them Mertz finds and how
# much it says about the pieces as they are.
#
#   ruby corpus/oddities.rb

Encoding.default_external = Encoding::UTF_8
require_relative "piece"

module Corpus
  # Puts one mistake of a kind in the middle of a piece. Each returns the moments and the tick
  # to look at, or nil if there is no room for it there.
  class Mistakes
    extend T::Sig

    Oddities = Mertz::Judging::Oddities
    Moments = T.type_alias { Oddities::Moments }

    # What to plant, and what may be said about it.
    KINDS = T.let(
      {
        stutter: %i[stutter hiccup burst],
        burst: %i[burst hiccup stutter jagged],
        dead_space: %i[dead_space jagged],
        stranger: %i[stranger],
        hop: %i[hop jagged],
        slip: %i[missing extra changed shifted]
      }.freeze,
      T::Hash[Symbol, T::Array[Symbol]]
    )

    # So many of each in every piece, always the same ones.
    TRIES = 8
    SEED = 7

    # Moments at either end that are left alone.
    EDGE = 14

    # Ticks between planted quick notes, and the fewest that they need.
    QUICK = 6
    ROOM = 24

    sig { params(moments: Moments).void }
    def initialize(moments)
      @moments = moments
      @random = T.let(Random.new(SEED), Random)
      @before = T.let(said(moments), T::Array[[Symbol, Integer]])
    end

    # What is said about the piece as it is.
    sig { returns(T::Array[[Symbol, Integer]]) }
    attr_reader :before

    # Kind => how many were found, and how many there were.
    sig { returns(T::Hash[Symbol, [Integer, Integer]]) }
    def found
      KINDS.to_h do |kind, names|
        planted = Array.new(TRIES) { plant(kind, at: @random.rand(EDGE...@moments.size - EDGE)) }.compact
        seen = planted.count { |moments, tick|
          (said(moments) - before).any? { |name, at| names.include?(name) && (at - tick).abs <= ROOM }
        }
        [kind, [seen, planted.size]]
      end
    end

    private

    sig { params(moments: Moments).returns(T::Array[[Symbol, Integer]]) }
    def said(moments) = Oddities.new(moments).call.map { |oddity| [oddity.kind, oddity.tick] }

    sig { params(kind: Symbol, at: Integer).returns(T.nilable([Moments, Integer])) }
    def plant(kind, at:)
      case kind
      when :stutter
        quick(at, notes: [T.must(@moments[at]).notes])
      when :burst
        others = [7, 3].map { |by| T.must(@moments[(at + by) % @moments.size]).notes }
        quick(at, notes: others)
      when :dead_space
        emptied(at)
      when :stranger
        moved(at, by: @random.rand(2) * 2 - 1, tune: false)
      when :hop
        moved(at, by: (@random.rand(2) * 2 - 1) * OCTAVE, tune: true)
      else
        without(at)
      end
    end

    OCTAVE = Mertz::OCTAVE

    sig { params(at: Integer, notes: T::Array[T::Array[Oddities::Note]]).returns(T.nilable([Moments, Integer])) }
    def quick(at, notes:)
      here, following = T.must(@moments[at]), T.must(@moments[at + 1])
      return if following.tick - here.tick < ROOM

      pace = (following.seconds - here.seconds) / (following.tick - here.tick)
      extra = notes.each.with_index(1).map { |together, index|
        by = QUICK * index
        moment(here, tick: here.tick + by, seconds: here.seconds + pace * by, notes: together)
      }
      [T.must(@moments[0..at]) + extra + T.must(@moments[at + 1..]), here.tick]
    end

    # The same moment with something else in it.
    sig do
      params(one: Oddities::Moment, notes: T::Array[Oddities::Note], tick: Integer, seconds: Float)
        .returns(Oddities::Moment)
    end
    def moment(one, notes:, tick: one.tick, seconds: one.seconds)
      Oddities::Moment.new(tick:, seconds:, measure: one.measure, notes:)
    end

    # Nothing more in the measure.
    sig { params(at: Integer).returns(T.nilable([Moments, Integer])) }
    def emptied(at)
      here = T.must(@moments[at])
      gone = @moments.select { |one| one.tick > here.tick && one.measure.number == here.measure.number }
      [@moments - T.must(gone[0...-1]), here.tick] if gone.size > 3
    end

    # The tune without one of its notes, of which only a measure that comes back can tell.
    sig { params(at: Integer).returns(T.nilable([Moments, Integer])) }
    def without(at)
      here = T.must(@moments[at])
      notes = here.notes.reject(&:tune)
      return if notes.size == here.notes.size

      left = notes.empty? ? [] : [moment(here, notes:)]
      [T.must(@moments[0...at]) + left + T.must(@moments[at + 1..]), here.tick]
    end

    sig { params(at: Integer, by: Integer, tune: T::Boolean).returns(T.nilable([Moments, Integer])) }
    def moved(at, by:, tune:)
      here = T.must(@moments[at])
      note = tune ? here.notes.find(&:tune) : here.notes.sample(random: @random)
      return unless note

      notes = here.notes.map { |one|
        one.equal?(note) ? Oddities::Note.new(pitch: one.pitch + by, stop: one.stop, tune: one.tune) : one
      }
      [@moments.dup.tap { |all| all[at] = moment(here, notes:) }, here.tick]
    end
  end
end

# Where the tune isn't marked, it is on top.
sing = lambda { |one|
  top = one.notes.map(&:pitch).max
  notes = one.notes.map { |note|
    Mertz::Judging::Oddities::Note.new(pitch: note.pitch, stop: note.stop, tune: note.pitch == top)
  }
  Mertz::Judging::Oddities::Moment.new(tick: one.tick, seconds: one.seconds, measure: one.measure, notes:)
}
results = Corpus::PIECES.map { |piece|
  moments = Mertz::Judging::Oddities.moments(piece.tab).map(&sing)
  mistakes = Corpus::Mistakes.new(moments)
  [mistakes.found, mistakes.before.size, moments.size]
}
Corpus::Mistakes::KINDS.each_key do |kind|
  seen, planted = results.map { |found, _, _| T.must(found[kind]) }.transpose.map(&:sum)
  puts(format("%-12s %3d of %3d found", kind, seen, planted))
end

said, moments = results.sum { |_, count, _| count }, results.sum { |_, _, count| count }
puts("#{said} places said to be odd in #{moments} moments of the pieces as they are.")
