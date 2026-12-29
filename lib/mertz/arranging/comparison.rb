# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    # Which of the ways to put a piano score on a guitar did better: as it is written, by a plan, or over a bass with a
    # tune that was found.
    #
    # A plan is the easiest to play and can be changed by hand. But it has one octave for a whole section, and takes the
    # top note on the beat for the tune, so it loses a tune that moves between the beats, tears it where a section ends,
    # and fails where the lowest note of a section has no string in the octave that suits the highest.
    class Comparison
      extend T::Sig

      # How much of the top line has to be there and stay in its octave. In 80 pieces for piano, what the plan made had
      # less 13 times, and a found tune carried more each time. Where the plan made more of it, a found tune was mostly
      # harder to play and carried little more.
      CARRIED = 0.85

      # The share of the top line that may sink two octaves before the tune has. In 123 plans for piano music seven are
      # past it, as a rule for a few high notes, and the other 116 have less than half.
      SUNK = 0.5

      # The share of the moments past the neck joint that hardly any guitar music has. None of 122 pieces has more than
      # one in a hundred.
      MOST_HIGH = 0.03

      sig { params(song: Songs::Midi::Song).void }
      def initialize(song)
        @song = song
        @carried = T.let({}.compare_by_identity, T::Hash[Tabs::Tab, Float])
      end

      # Whether most of the top line is there, in its octave, and didn't sink.
      sig { params(tab: Tabs::Tab).returns(T::Boolean) }
      def carried?(tab) = carried(tab) >= CARRIED && !sunk?(tab)

      # Whether hardly any of it is high up the neck.
      sig { params(tab: Tabs::Tab).returns(T::Boolean) }
      def self.reachable?(tab) = high(tab) <= MOST_HIGH

      # The share of the moments past the neck joint.
      sig { params(tab: Tabs::Tab).returns(Float) }
      def self.high(tab)
        tab.steps.count { |step| (step.shape.frets.max || 0) > Guitar::NECK_JOINT }.fdiv([tab.steps.size, 1].max)
      end

      # Whether a found tune is worth more than what the plan made, or enough where the other sank. That the hand gets
      # there comes first.
      sig { params(found: Tabs::Tab, planned: Tabs::Tab).returns(T::Boolean) }
      def better?(found, planned:)
        more = worth(found) > worth(planned) || (sunk?(planned) && worth(found) >= CARRIED)
        more && in_time?(found, planned:)
      end

      # Whether a tab carries so much, low enough on the neck, that no other is worth trying.
      sig { params(tab: Tabs::Tab).returns(T::Boolean) }
      def enough?(tab) = worth(tab) >= CARRIED && !sunk?(tab)

      private

      # What it carries of the top line. Each moment that is high up the neck, past those that are usual, costs as much
      # as a note that is gone or torn.
      sig { params(tab: Tabs::Tab).returns(Float) }
      def worth(tab) = carried(tab) - [Comparison.high(tab) - MOST_HIGH, 0].max

      sig { params(tab: Tabs::Tab).returns(Float) }
      def carried(tab)
        @carried[tab] ||= top_line.carried(tab)
      end

      sig { params(tab: Tabs::Tab).returns(T::Boolean) }
      def sunk?(tab) = top_line.sunk(tab) > SUNK

      sig { returns(Voices::TopLine) }
      def top_line
        @top_line ||= T.let(
          Voices::TopLine.new(@song, tracks: Piano::Hands.new(@song).lead),
          T.nilable(Voices::TopLine)
        )
      end

      # Whether the left hand gets there, or is late no more often than in the other.
      sig { params(found: Tabs::Tab, planned: Tabs::Tab).returns(T::Boolean) }
      def in_time?(found, planned:)
        late = hurried(found)
        late <= Simplifying::Levels::MOST_HURRIED || late <= hurried(planned)
      end

      # The share of the moments that the left hand gets to too late.
      sig { params(tab: Tabs::Tab).returns(Float) }
      def hurried(tab) = Guitar::Haste.in(tab.steps, clock: tab.clock).size.fdiv(tab.steps.size)
    end
  end
end
