# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    module Sections
      # A MIDI file that somebody played in at a keyboard. Its notes are certain, but they aren't on
      # any beat, and its measures mean nothing. So it is read like a recording that was heard
      # perfectly.
      module Performance
        extend T::Sig

        # How strongly every note starts and sounds, from 0 to 1, if nobody says how loud it is. Otherwise it is in
        # between the other two. They are all sure enough that no rule doubts them.
        CERTAIN = 0.9
        SOFTEST = 0.76
        LOUDEST = 1.0

        # Seconds before the first note and after the last one.
        AROUND = 0.3

        # The keys of a piano.
        KEYS = 88

        # A note as the seconds that it starts and stops at, its piano key, and how strong it is.
        Played = T.type_alias { [Float, Float, Integer, Float] }

        T::Sig::WithoutRuntime.sig { params(song: Songs::Midi::Song).returns(Reading) }
        def self.read(song) = Reading.new(frames(played(song)), certain: true)

        # The same for notes that were heard one by one, if they go on at another speed somewhere. Where one tempo is
        # right for all of them it is nil.
        T::Sig::WithoutRuntime.sig { params(notes: T::Array[HeardNote]).returns(T.nilable(Reading)) }
        def self.changing(notes)
          keys = notes.map { |note|
            [note.start, note.stop, within(note.pitch) - Recognizer::LOWEST_PITCH, CERTAIN]
          }
          heard = frames(keys)
          Reading.new(heard, certain: true) if Timing::Pulse.new(Ear.new(heard)).changes?
        end

        # The same for what was heard in a recording of a piano. beside hears another arrangement of the song, which may
        # hold the tune where a piano lets it fade.
        T::Sig::WithoutRuntime.sig do
          params(notes: T::Array[Piano::Note], loudness: T.nilable(Loudness), beside: T.nilable(Ear)).returns(Reading)
        end
        def self.of(notes, loudness: nil, beside: nil)
          softest, loudest = notes.map(&:velocity).minmax
          range = [loudest.to_i - softest.to_i, 1].max
          keys = notes.map do |note|
            strength = SOFTEST + (LOUDEST - SOFTEST) * (note.velocity - softest.to_i) / range
            [note.start, note.stop, within(note.pitch) - Recognizer::LOWEST_PITCH, strength]
          end

          Reading.new(frames(keys), loudness:, beside:, certain: true)
        end

        T::Sig::WithoutRuntime.sig { params(notes: T::Array[Played]).returns(T::Array[Frame]) }
        def self.frames(notes)
          rows = row_at((notes.map { |note| note[1] }.max || 0.0) + AROUND) + 1
          onsets, sounding = blank(rows), blank(rows)
          notes.each do |note|
            start, stop, key, strength = note
            T.must(onsets[row_at(start)])[key] = strength
            (row_at(start)..row_at(stop)).each { |row| T.must(sounding[row])[key] = strength }
          end

          onsets.zip(sounding).each_with_index.map { |(struck, heard), row|
            Frame.new(time: row * BeatFinder::STEP, onsets: struck, sounding: T.must(heard))
          }
        end

        T::Sig::WithoutRuntime.sig { params(song: Songs::Midi::Song).returns(T::Array[Played]) }
        def self.played(song)
          clock = Songs::Clock.new(song.tempos.map { |tick, bpm| [tick.round, bpm] })
          song.notes.map do |start, stop, pitch|
            key = within(pitch) - Recognizer::LOWEST_PITCH
            [clock.seconds_at(start.round) + AROUND, clock.seconds_at(stop.round) + AROUND, key, CERTAIN]
          end
        end

        # A file may have notes that no piano has. They move by octaves.
        T::Sig::WithoutRuntime.sig { params(pitch: Integer).returns(Integer) }
        def self.within(pitch)
          lowest, highest = Ear::PITCHES.minmax
          return T.must(lowest) + (pitch - T.must(lowest)) % OCTAVE if pitch < T.must(lowest)

          pitch > T.must(highest) ? T.must(highest) - (T.must(highest) - pitch) % OCTAVE : pitch
        end

        T::Sig::WithoutRuntime.sig { params(time: Float).returns(Integer) }
        def self.row_at(time) = (time / BeatFinder::STEP).round

        T::Sig::WithoutRuntime.sig { params(rows: Integer).returns(T::Array[T::Array[Float]]) }
        def self.blank(rows) = Array.new(rows) { Array.new(KEYS, 0.0) }

        private_class_method :played, :within, :row_at, :blank
      end
    end
  end
end
