# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    # Puts the notes back where they were written that Converter had put in another octave.
    #
    # Converter weighs an octave against a move of the hand. That shows how well music suits a guitar, but whoever wrote
    # for one meant every note, and moved the hand for it. A run whose top comes down an octave is no run any more. So all
    # notes go back, and only where the hand has no time to get to may one stay in another octave. A note that goes on by
    # a step never does.
    #
    # In 71 graded guitar pieces 532 notes were in another octave, and 32 are now. Of 1000 moves 7 come too soon for the hand,
    # where it was 6.
    class AsWritten
      extend T::Sig

      # How often to look for moves that come too soon, since a new fingering may have others.
      LOOKS = 3

      # In semitones.
      STEP = 2

      # In ticks: a line goes on if its next note comes as soon as this.
      SOON = BEAT

      # The song and the settings that the tab was made with.
      T::Sig::WithoutRuntime.sig { params(song: Songs::Midi::Song, title: String, capo: Integer).void }
      def initialize(song, title:, capo: 0)
        @converter = T.let(Converter.new(song, title:, capo:), Converter)
        @notes = T.let(song.quantised.first, T::Array[Span])
      end

      # The same tab if it has every note in its octave.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(Tabs::Tab) }
      def call(tab)
        return tab if tab.result.octaved.empty?

        most = [0, too_soon(tab).size]
        loose = T.let({}, T::Hash[Integer, Symbol])
        LOOKS.times.reduce(fingered(tab, loose:)) do |best, _|
          break best if (trouble(best) <=> most).to_i <= 0

          loosen(loose, tab: best)
          other = fingered(tab, loose:)
          (trouble(other) <=> trouble(best)).to_i.negative? ? other : best
        end
      end

      private

      # With every note in its octave, but for the moments that are loose. There a line is too, unless nothing else helps.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab, loose: T::Hash[Integer, Symbol]).returns(Tabs::Tab) }
      def fingered(tab, loose:)
        by = tab.result.transpose
        held = @notes.map { |start, _, pitch| [start, pitch] }.select { |note|
          loose[note.first].nil? || (loose[note.first] == :line && line.include?(note))
        }
        constraints = Guitar::Constraints.new(held: held.to_set { |start, pitch| [start, pitch + by] })
        @converter.tab(tuning: tab.result.tuning, transpose: by, constraints:)
      end

      # The jumps that no hand makes, and then the moves that come too soon.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns([Integer, Integer]) }
      def trouble(tab) = [jumps(tab).size, too_soon(tab).size]

      # Loosens the moments of the moves that come too soon, and of a jump all of it the second time.
      T::Sig::WithoutRuntime.sig { params(loose: T::Hash[Integer, Symbol], tab: Tabs::Tab).void }
      def loosen(loose, tab:)
        far = around(jumps(tab), steps: tab.steps)
        far.each { |tick| loose[tick] = loose.key?(tick) ? :all : :line }
        around(too_soon(tab), steps: tab.steps).each { |tick| loose[tick] ||= :line }
      end

      # Ticks where the hand lands too late.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T::Array[Integer]) }
      def too_soon(tab) = Guitar::Haste.of(tab)

      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T::Array[Integer]) }
      def jumps(tab) = Finishing::Jumps.new(tab).places.map { |place| tab.steps.fetch(place).tick }

      # Those moments, and the ones that the hand comes from.
      T::Sig::WithoutRuntime.sig {
        params(late: T::Array[Integer], steps: T::Array[Guitar::Step]).returns(T::Set[Integer])
      }
      def around(late, steps:)
        Common::Neighbors.in(steps.map(&:tick)).select { |_, tick| late.include?(tick) }.flatten.to_set
      end

      # The highest notes that come from the one before, or lead to the next, by a step.
      T::Sig::WithoutRuntime.sig { returns(T::Set[Strike]) }
      def line
        @line ||= T.let(
          begin
            tops = @notes.group_by(&:first).sort.map { |start, struck| [start, T.must(struck.map(&:last).max)] }
            Common::Neighbors.in(tops).select { |one, other| step?(one, other) }.flatten(1).to_set
          end,
          T.nilable(T::Set[Strike])
        )
      end

      T::Sig::WithoutRuntime.sig { params(one: Strike, other: Strike).returns(T::Boolean) }
      def step?(one, other)
        other.first - one.first <= SOON && (other.last - one.last).abs.between?(1, STEP)
      end
    end
  end
end
