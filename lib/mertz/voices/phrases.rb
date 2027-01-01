# typed: strict
# frozen_string_literal: true

module Mertz
  module Voices
    # Where a tune breathes.
    module Phrases
      extend T::Sig

      # Measures, cut wherever the tune rests or holds a long note before the barline. among is
      # which of them to look at, usually all.
      T::Sig::WithoutRuntime.sig do
        params(tab: Tabs::Tab, long: Integer, among: T::Array[Songs::Measure]).returns(
          T::Array[T::Array[Songs::Measure]]
        )
      end
      def self.of(tab, long: HALF, among: tab.measures)
        lead = tab.markings.lead
        sung = tab.steps.filter_map { |step|
          pitch = lead.empty? ? step.ends.keys.max : lead[step.tick]
          [step.tick, step.ends.fetch(pitch, step.tick)] if pitch
        }
        among.slice_when { |_, following| breath?(sung, at: following.start, long:) }.to_a
      end

      # sung is where each note of the tune starts and stops.
      T::Sig::WithoutRuntime.sig {
        params(sung: T::Array[[Integer, Integer]], at: Integer, long: Integer).returns(T::Boolean)
      }
      def self.breath?(sung, at:, long:)
        index = sung.bsearch_index { |start, _| start >= at } || sung.size
        return true if index.zero?

        start, stop = T.must(sung[index - 1])
        stop < at || at - start >= long
      end
    end
  end
end
