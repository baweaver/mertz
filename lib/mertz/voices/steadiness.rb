# typed: strict
# frozen_string_literal: true

module Mertz
  module Voices
    # Whether what belongs together stays in one octave.
    #
    # A guitar has less room than what is played on it, so notes move by octaves. As long as those near each other,
    # in time and in pitch, all moved alike, nobody notices. Where each went its own way, a figure that comes back
    # comes back in other octaves, and can't be followed.
    #
    # Each note of a tab is found again in the song, and says how many octaves it has moved. The answer is how many of
    # those around it say the same. The tune is only held against itself, and so is what accompanies it. In
    # guitar pieces that Mertz fits to the strings it is 99 of 100.
    class Steadiness
      extend T::Sig

      # In ticks and semitones: how far a note looks around.
      NEAR = BAR
      CLOSE = 6

      # How far a tab may be from the key of the song.
      SHIFTS = T.let(-5..6, T::Range[Integer])

      # A note of the song that the tab has: when, how high it was written, how many octaves it moved, and whether it is
      # of the tune.
      class Moved < T::Struct
        const :tick, Integer
        const :written, Integer
        const :octaves, Integer
        const :tune, T::Boolean
      end

      T::Sig::WithoutRuntime.sig { params(song: Songs::Midi::Song, tab: Tabs::Tab).void }
      def initialize(song, tab)
        @song = song
        @tab = tab
      end

      # From 0 to 1.
      T::Sig::WithoutRuntime.sig { returns(Float) }
      def score
        shares = agreed
        shares.empty? ? 1.0 : shares.sum(0.0) / shares.size
      end

      private

      # For each note, the share of those around it that moved as it did.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Float]) }
      def agreed
        notes = moved
        around = Common::Surroundings.along(notes, at: notes.map(&:tick), within: NEAR) { |one, other|
          one.tune == other.tune && (one.written - other.written).abs <= CLOSE
        }
        around.ask { |note, near, _|
          near.empty? ? 1.0 : near.count { |other| notes.fetch(other).octaves == note.octaves }.fdiv(near.size)
        }
      end

      # In order of time.
      T::Sig::WithoutRuntime.sig { returns(T::Array[Moved]) }
      def moved
        by = shift
        lead = @tab.markings.lead
        struck.filter_map do |tick, pitch|
          same = written.fetch(tick, []).select { |note| ((note + by - pitch) % OCTAVE).zero? }
          tune = lead[tick] == pitch
          note = tune ? same.max : same.min_by { |one| (one + by - pitch).abs }
          Moved.new(tick:, written: note, octaves: (pitch - note - by) / OCTAVE, tune:) if note
        end
      end

      T::Sig::WithoutRuntime.sig { returns(T::Array[Strike]) }
      def struck = @struck ||= T.let(
        @tab.steps.flat_map { |step| step.ends.keys.sort.map { |pitch| [step.tick, pitch] } },
        T.nilable(T::Array[Strike])
      )

      # Tick => what the song strikes there.
      T::Sig::WithoutRuntime.sig { returns(T::Hash[Integer, T::Array[Integer]]) }
      def written
        @written ||= T.let(
          @song.quantised.first.group_by(&:first).transform_values { |notes| notes.map(&:last) },
          T.nilable(T::Hash[Integer, T::Array[Integer]])
        )
      end

      # Semitones from the song's key to the tab's: where the most of its notes are the song's.
      T::Sig::WithoutRuntime.sig { returns(Integer) }
      def shift
        T.must(
          SHIFTS.max_by { |by|
            struck.count { |tick, pitch|
              written.fetch(tick, []).any? { |note| ((note + by - pitch) % OCTAVE).zero? }
            }
          }
        )
      end
    end
  end
end
