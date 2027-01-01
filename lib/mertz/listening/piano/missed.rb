# typed: strict
# frozen_string_literal: true

module Mertz
  module Listening
    class Piano
      # The few notes that the model for pianos missed, mostly low ones, which the recognizer for everything else has.
      # That one hears far too many, so the sound has to say so as well: the note rises at its own frequency where it starts.
      # And another recording of the song has to have it.
      #
      # In twelve pieces that a computer played on its piano, where next to nothing is missed, the recognizer alone would
      # have added hundreds of notes. The sound left 3 of them, and 2 were right. In recordings of people more is missing.
      class Missed
        extend T::Sig

        # How clearly a note starts.
        CLEAR = 0.56

        # Seconds in which the same note, or one that has it as an overtone, explains it.
        SAME = 0.2
        TOGETHER = 0.1

        # Decibels: how much louder its frequency is after the start than before, and how loud next to a full sound.
        RISE = 12
        LEVEL = -38

        # Seconds that are listened to, and how far they are from the start.
        LONG = 0.17
        BEFORE = 0.02

        # Decibels for a tenfold ratio of powers, and what silence counts as.
        DECIBELS = 10
        SILENCE = 1e-10

        # The frequency of A4 and its number.
        TUNING = 440.0
        A4 = 69

        # The ear is that of the recognizer, and beside is one for the other recording.
        T::Sig::WithoutRuntime.sig { params(ear: Sections::Ear, recording: Recording, beside: Sections::Ear).void }
        def initialize(ear, recording:, beside:)
          @ear = ear
          @beside = beside
          @samples = T.let(recording.samples, T::Array[Float])
          @rate = T.let(recording.rate, Integer)
        end

        # Those that are missing among the notes. They are as loud as most.
        T::Sig::WithoutRuntime.sig { params(notes: T::Array[Note]).returns(T::Array[Note]) }
        def among(notes)
          velocity = notes.map(&:velocity).sort[notes.size / 2] or return []
          second = Checking::Second.new(@beside, starts: notes.map { |note| [note.start, note.pitch] })
          return [] unless second.sure?

          found = Sections::Ear::PITCHES.flat_map { |pitch|
            rows_of(pitch, notes).map { |row| note(pitch, row:, velocity:) }
          }
          found.select { |note| second.starts?(note.pitch, at: note.start) }
        end

        private

        # The frames in which a missing note starts. What starts again right away is the same one.
        T::Sig::WithoutRuntime.sig { params(pitch: Integer, notes: T::Array[Note]).returns(T::Array[Integer]) }
        def rows_of(pitch, notes)
          rows = @ear.starts(pitch, least: CLEAR).select { |row| missed?(pitch, row * Sections::Ear::STEP, notes) }
          same = rows.slice_when { |one, other| (other - one) * Sections::Ear::STEP > SAME }
          same.map { |starts| starts.fetch(0) }
        end

        T::Sig::WithoutRuntime.sig { params(pitch: Integer, row: Integer, velocity: Integer).returns(Note) }
        def note(pitch, row:, velocity:)
          start, stop = [row, @ear.fades(pitch, row:) + 1].map { |at| at * Sections::Ear::STEP }
          Note.new(pitch:, start: T.must(start), stop: T.must(stop), velocity:, begins: true, ends: true)
        end

        T::Sig::WithoutRuntime.sig { params(pitch: Integer, start: Float, notes: T::Array[Note]).returns(T::Boolean) }
        def missed?(pitch, start, notes)
          first = notes.bsearch_index { |note| note.start > start - SAME } || notes.size
          near = notes.drop(first).take_while { |note| note.start < start + SAME }
          near.none? { |note| explains?(note, pitch, start) } && rises?(pitch, start)
        end

        T::Sig::WithoutRuntime.sig { params(note: Note, pitch: Integer, start: Float).returns(T::Boolean) }
        def explains?(note, pitch, start)
          return true if note.pitch == pitch

          (note.start - start).abs < TOGETHER && Sections::Strikes::OVERTONES.include?(pitch - note.pitch)
        end

        T::Sig::WithoutRuntime.sig { params(pitch: Integer, start: Float).returns(T::Boolean) }
        def rises?(pitch, start)
          after = level(pitch, from: start + BEFORE)
          after > LEVEL && after - level(pitch, from: start - BEFORE - LONG) > RISE
        end

        # How loud the frequency of a note is, in decibels.
        T::Sig::WithoutRuntime.sig { params(pitch: Integer, from: Float).returns(Float) }
        def level(pitch, from:)
          turn = 2 * Math::PI * TUNING * 2.0 ** ((pitch - A4).fdiv(OCTAVE)) / @rate
          first, size = (from * @rate).round, (LONG * @rate).round
          return DECIBELS * Math.log10(SILENCE) if first.negative?

          real = imaginary = 0.0
          (@samples[first, size] || []).each_with_index do |sample, at|
            part = sample * (1 - Math.cos(2 * Math::PI * at / size))
            real += part * Math.cos(turn * at)
            imaginary += part * Math.sin(turn * at)
          end

          DECIBELS * Math.log10((real ** 2 + imaginary ** 2) / (size / 2.0) ** 2 + SILENCE)
        end
      end
    end
  end
end
