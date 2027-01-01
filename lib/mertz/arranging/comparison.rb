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

      # What a plan has to be worth, by all that counts but its height, so that nobody looks for another tab. In 86 plans that
      # carried less than 95% or lay low, asking from 0.95 down left the better tab lying 3 times. With 0.9 it was 19 times,
      # and with 0.85 28 times.
      ENOUGH = 0.95

      # And how much of its tune may sink two octaves.
      FEW_SUNK = 0.2

      # What each octave costs that the tune lies lower on average than it was written, in shares of the tune that are gone or
      # torn. That is our own judgement: a tune with every note in its place an octave down is worth as much as a bright one
      # that is torn in a fifth of its notes.
      LOWER = 0.2

      # The share of the moments past the neck joint that hardly any guitar music has. None of 122 pieces has more than
      # one in a hundred.
      MOST_HIGH = 0.03

      T::Sig::WithoutRuntime.sig { params(song: Songs::Midi::Song).void }
      def initialize(song)
        @song = song
        @carried = T.let({}.compare_by_identity, T::Hash[Tabs::Tab, Float])
      end

      # Whether most of the top line is there, in its octave.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T::Boolean) }
      def carried?(tab) = carried(tab) >= CARRIED

      # Whether hardly any of it is high up the neck.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T::Boolean) }
      def self.reachable?(tab) = high(tab) <= MOST_HIGH

      # The share of the moments past the neck joint.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(Float) }
      def self.high(tab)
        tab.steps.count { |step| (step.shape.frets.max || 0) > Guitar::NECK_JOINT }.fdiv([tab.steps.size, 1].max)
      end

      # Whether what a plan made is so good that it isn't worth the time to look for the tune.
      T::Sig::WithoutRuntime.sig { params(planned: Tabs::Tab).returns(T::Boolean) }
      def enough?(planned) = playable(planned) >= ENOUGH && top_line.sunk(planned) <= FEW_SUNK

      # Whether a tab carries so much, within reach, that the highest notes aren't worth trying as the tune.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T::Boolean) }
      def settled?(tab) = playable(tab) >= CARRIED

      # Whether a found tune is worth more than what the plan made.
      T::Sig::WithoutRuntime.sig { params(found: Tabs::Tab, planned: Tabs::Tab).returns(T::Boolean) }
      def better?(found, planned:) = worth(found) > worth(planned)

      # What a tab is worth, to compare it with another of the same music. 1 is every note of the tune in its place, and
      # nothing out of reach.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(Float) }
      def worth(tab) = playable(tab) - LOWER * top_line.depth(tab)

      private

      # What it carries of the top line. Each moment that is high up the neck, or that the left hand gets to too late,
      # costs as much as a note that is gone or torn, past those that are usual.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(Float) }
      def playable(tab)
        high = [Comparison.high(tab) - MOST_HIGH, 0].max
        late = [hurried(tab) - Simplifying::Levels::MOST_HURRIED, 0].max
        carried(tab) - high - late
      end

      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(Float) }
      def carried(tab)
        @carried[tab] ||= top_line.carried(tab)
      end

      T::Sig::WithoutRuntime.sig { returns(Voices::TopLine) }
      def top_line
        @top_line ||= T.let(
          begin
            lead = Piano::Hands.new(@song).lead
            Voices::TopLine.new(@song, tracks: lead, over: Voices::TuneBelow.figures(@song, lead:))
          end,
          T.nilable(Voices::TopLine)
        )
      end

      # The share of the moments that the left hand gets to too late.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(Float) }
      def hurried(tab) = Guitar::Haste.of(tab).size.fdiv([tab.steps.size, 1].max)
    end
  end
end
