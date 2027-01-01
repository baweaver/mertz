# typed: strict
# frozen_string_literal: true

module Mertz
  module Voices
    # Notes that an accompaniment strikes over and over, such as a pedal point. The ear stops following
    # them, and so should the player: they are the first to go from a crowded passage, and quieter than
    # the rest.
    module Drones
      extend T::Sig

      # So many strikes of one pitch are a drone, if none is further than this from the one before.
      FEWEST = 3
      WITHIN = T.let(2 * BEAT, Integer)

      # How loud they are next to the other notes under a tune.
      QUIETER = 0.6

      # Every strike of a drone but its first, which the ear still follows. notes leave out the tune.
      T::Sig::WithoutRuntime.sig { params(notes: T::Array[Span]).returns(T::Set[Strike]) }
      def self.in(notes)
        found = notes.group_by(&:last).flat_map do |pitch, same|
          starts = same.map(&:first).uniq.sort
          runs = starts.slice_when { |one, other| other - one > WITHIN }.select { |run| run.size >= FEWEST }
          runs.flat_map { |run| run.drop(1).map { |start| [start, pitch] } }
        end

        found.to_set
      end

      # The same in a tab.
      T::Sig::WithoutRuntime.sig { params(tab: Tabs::Tab).returns(T::Set[Strike]) }
      def self.of(tab)
        lead = tab.markings.lead
        self.in(tab.spans.reject { |start, _, pitch| lead[start] == pitch })
      end
    end
  end
end
