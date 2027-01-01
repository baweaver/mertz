# typed: strict
# frozen_string_literal: true

module Mertz
  module Arranging
    module Solo
      # Lets the notes of a chord ring where a piano or an orchestra strikes them again.
      #
      # A hand that plays the same chord on every beat has no fingers left for anything else, and the ear learns
      # nothing from it that it doesn't know. A guitar rings on. So in each measure a chord is struck once, and as long
      # as it stays the same only its bass goes on. If it has none and the tune is silent, its top note goes on alone,
      # so that the pulse stays.
      #
      # A chord that changes in part is struck again. To hold what is the same in it was tried, and tied up strings
      # that the bass and the inner voices needed, so that they broke off more often. A broken chord isn't touched
      # either, since its notes come one by one.
      class Sustained
        extend T::Sig

        # With fewer notes at once it isn't a chord.
        CHORD = 2

        # E3. A chord that starts lower has a bass.
        BASS_BELOW = 52

        # In ticks: what stopped longer ago than this has to be struck again.
        SILENCE = T.let(BEAT / 2, Integer)

        # played may have the notes of the tune in it, which stay.
        T::Sig::WithoutRuntime.sig { params(played: Line, tune: Line, measures: T::Array[Songs::Measure]).void }
        def initialize(played, tune:, measures:)
          sung = tune.to_set { |note| [note.start, note.pitch] }
          own, under = played.partition { |note| sung.include?([note.start, note.pitch]) }
          @own = T.let(own, Line)
          @under = T.let(under, Line)
          @beats = T.let(tune.to_set(&:start), T::Set[Integer])
          @measures = measures
        end

        T::Sig::WithoutRuntime.sig { returns(Line) }
        def call
          chords = @under.group_by(&:start).sort.map(&:last)
          bars = chords.group_by { |notes| @measures.index { |measure| measure.include?(notes.fetch(0).start) } }
          kept = bars.values.flat_map { |inside| ringing(inside) }
          [*@own, *kept].sort_by { |note| [note.start, -note.pitch] }
        end

        private

        # The notes that are struck in a measure.
        T::Sig::WithoutRuntime.sig { params(chords: T::Array[Line]).returns(Line) }
        def ringing(chords)
          held = T.let({}, T::Hash[Integer, Sounding])
          struck = chords.flat_map { |chord|
            above = above_bass(chord)
            next pulse(chord, above:, held:) if again?(above, held:)

            over = above.filter_map { |note| held[note.pitch] }
            above.each { |note| held[note.pitch] = note }
            [*over, *(chord - above)]
          }
          [*struck, *held.values]
        end

        # What goes on of a chord that is held.
        T::Sig::WithoutRuntime.sig { params(chord: Line, above: Line, held: T::Hash[Integer, Sounding]).returns(Line) }
        def pulse(chord, above:, held:)
          above.each { |note| held[note.pitch] = longer(held.fetch(note.pitch), note) }
          bass = chord - above
          bass.empty? && !@beats.include?(chord.fetch(0).start) ? chord.take(1) : bass
        end

        T::Sig::WithoutRuntime.sig { params(above: Line, held: T::Hash[Integer, Sounding]).returns(T::Boolean) }
        def again?(above, held:)
          above.size >= CHORD && above.all? { |note| rings?(held[note.pitch], note) }
        end

        # What may ring on, highest first.
        T::Sig::WithoutRuntime.sig { params(chord: Line).returns(Line) }
        def above_bass(chord)
          chord.fetch(-1).pitch < BASS_BELOW ? chord.take(chord.size - 1) : chord
        end

        T::Sig::WithoutRuntime.sig { params(before: T.nilable(Sounding), note: Sounding).returns(T::Boolean) }
        def rings?(before, note) = !before.nil? && note.start - before.stop <= SILENCE

        # The first of two, until the second is over.
        T::Sig::WithoutRuntime.sig { params(before: Sounding, note: Sounding).returns(Sounding) }
        def longer(before, note)
          Sounding.new(start: before.start, stop: [before.stop, note.stop].max, pitch: note.pitch)
        end
      end
    end
  end
end
