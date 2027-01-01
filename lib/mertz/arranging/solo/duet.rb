# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Solo
      # The same music for two guitars: the tune with a note under it, and a bass with the
      # rest of the chords. Each has less to do than one player would.
      class Duet
        extend T::Sig

        # Notes between the tune and the bass, in all and for the first guitar.
        MOST = 4
        FOR_FIRST = 1

        T::Sig::WithoutRuntime.sig { params(attempt: Attempt).void }
        def initialize(attempt)
          @attempt = attempt
        end

        # The first guitar and the second.
        T::Sig::WithoutRuntime.sig { returns([Tabs::Tab, Tabs::Tab]) }
        def call
          inner = @attempt.support.inner(most: MOST).map(&:first).group_by(&:start)
          first = inner.values.flat_map { |notes| on_beat?(notes) ? notes.first(FOR_FIRST) : [] }
          second = inner.values.flatten - first
          if @attempt.support.bass.empty? && second.empty?
            raise Error, "there is only a tune, and nothing for a second guitar to play"
          end

          [
            @attempt.part(@attempt.tune, lead: @attempt.tune, extra: first, name: "guitar 1"),
            @attempt.part(@attempt.support.bass, lead: [], extra: second, name: "guitar 2")
          ]
        end

        private

        T::Sig::WithoutRuntime.sig { params(notes: Line).returns(T::Boolean) }
        def on_beat?(notes)
          tick = T.must(notes.first).start
          Songs::Measure.at(@attempt.measures, tick:).on_beat?(tick)
        end
      end
    end
  end
end
