# typed: strict
# frozen_string_literal: true

module Mertz
  module Tabs
    # How many notes of a song are left in an arrangement of it.
    class Kept < T::Struct
      extend T::Sig

      # In ticks: how far a note may be from where it was written. A chord that is rolled out comes together.
      NEAR = T.let(BEAT / 8, Integer)

      # All the notes of the song.
      const :written, Integer

      # Those that the tab has, and those of them that are in another octave.
      const :notes, Integer
      const :moved, Integer

      # A note counts once, however many octaves of it the tab has.
      T::Sig::WithoutRuntime.sig { params(tab: Tab, song: Songs::Midi::Song).returns(Kept) }
      def self.of(tab, song:)
        written = song.quantised.first.map { |start, _, pitch| [start, pitch + tab.result.transpose] }.uniq
        waiting = written.group_by(&:first).transform_values { |notes| notes.map(&:last) }
        octaves = tab.steps.flat_map { |step|
          step.shape.pitches.filter_map { |pitch| taken(waiting, tick: step.tick, pitch:) }
        }
        new(written: written.size, notes: octaves.size, moved: octaves.count { |octave| !octave.zero? })
      end

      # Takes the nearest note of that name out of those that wait, and says how far away in pitch it was.
      T::Sig::WithoutRuntime.sig {
        params(waiting: T::Hash[Integer, T::Array[Integer]], tick: Integer, pitch: Integer).returns(T.nilable(Integer))
      }
      def self.taken(waiting, tick:, pitch:)
        (0..NEAR).flat_map { |away| [tick - away, tick + away] }.each do |at|
          notes = waiting[at] or next
          note = notes.select { |one| ((one - pitch) % OCTAVE).zero? }.min_by { |one| (one - pitch).abs } or next
          notes.delete(note)
          return pitch - note
        end

        nil
      end

      private_class_method :taken

      # Such as "745 of 937 notes, 64 of them in another octave".
      T::Sig::WithoutRuntime.sig { returns(String) }
      def to_s
        "#{notes} of #{written} notes#{", #{moved} of them in another octave" if moved.positive?}"
      end
    end
  end
end
