# typed: false
# frozen_string_literal: true

require "tmpdir"

module Mertz
  module Listening
    module Sections
      RSpec.describe Sections::Performance do
        # A scale over a bass, at 100 quarters a minute in a file that says 120. Nobody plays quite in time.
        let(:song) {
          random = Random.new(2)
          at = -> (beat) { beat * 57.6 + random.rand(-1.0..1.0) }
          scale = Array.new(96) { |note|
            [at.(note / 2.0), at.(note / 2.0 + 0.45), [72, 74, 76, 77, 79, 77, 76, 74][note % 8]]
          }
          bass = Array.new(12) { |bar| [at.(bar * 4), at.(bar * 4 + 3.8), [40, 45, 43, 47][bar % 4]] }
          Songs::Midi::Song.new(
            tracks: [scale, bass].map(&:sort),
            tempos: [[0.0, 120.0]],
            meters: [[0, 4, 4]],
            keys: [[0.0, 0]]
          )
        }

        def on_eighths(notes) = notes.count { |start, _, _| (start % 24).zero? }.fdiv(notes.size)

        it "puts what was played on the beat" do
          read = described_class.read(song).song
          expect(on_eighths(song.notes)).to(be < 0.2)
          expect(on_eighths(read.notes)).to(be > 0.9)
        end

        it "keeps notes that a guitar doesn't have, and moves what no piano has by octaves" do
          low = song.tracks.last.map { |start, stop, pitch| [start, stop, pitch - 24] }
          deep = Songs::Midi::Song.new(
            tracks: [song.tracks.first, low],
            tempos: song.tempos,
            meters: song.meters,
            keys: song.keys
          )
          basses = described_class.read(deep).song.notes.map(&:last).select { |pitch| pitch < 60 }
          expect(basses.uniq).to(match_array([28, 21, 31, 23]))
        end

        it "knows how loud each note of a piano was, and doubts none of them" do
          clock = 60 / 100.0 / 2
          notes = Array.new(64) { |at|
            Piano::Note.new(
              pitch: 72 + at % 5,
              start: at * clock,
              stop: (at + 0.9) * clock,
              velocity: at.even? ? 100 : 40,
              begins: true,
              ends: true
            )
          }
          reading = described_class.of(notes)
          loud, soft = reading.notes.partition { |note|
            (reading.grid.time_of(note.at) / clock).round.even?
          }
          expect(reading.notes.size).to(eq(64))
          expect(loud.map(&:onset).min).to(be > soft.map(&:onset).max)
        end

        it "keeps a note that is struck again while the pedal holds it" do
          pedal = song.tracks.last
          repeated = Array.new(96) { |note| [note * 28.8, (note + 1) * 28.8, [72, 72, 76, 76][note % 4]] }
          read = described_class.read(song.with(tracks: [repeated, pedal])).song
          expect(read.notes.count { |note| note.last >= 72 }).to(be_within(4).of(96))
        end

        def played(notes)
          notes.map { |pitch, *times|
            start, stop = times
            Piano::Note.new(pitch:, start:, stop:, velocity: 80, begins: true, ends: true)
          }
        end

        # A steady beat of quarters under everything.
        let(:beat) { Array.new(64) { |at| [45 + at % 4 * 2, at * 0.6, at * 0.6 + 0.5] } }

        it "keeps every note of a full chord" do
          chord = [48, 52, 55, 60, 64, 67, 72, 76].map { |pitch| [pitch, 12.0, 12.5] }
          song = described_class.of(played([*beat, *chord])).song
          start = song.notes.find { |_, _, pitch| pitch == 76 }.first
          expect(song.notes.select { |at, _, _| at == start }.map(&:last)).to(include(*chord.map(&:first)))
        end

        it "puts a rolled chord back together" do
          roll = [48, 55, 60, 64].each_with_index.map { |pitch, at| [pitch, 11.7 + at * 0.1, 13.0] }
          notes = described_class.of(played([*beat.reject { |_, start, _| start.between?(11.5, 12.5) }, *roll])).notes
          chord = notes.select { |note| roll.map(&:first).include?(note.pitch) }
          expect(chord.map(&:at).uniq.size).to(eq(1))
        end

        it "takes the lower of two octaves for the tune where the upper one is too high for a voice" do
          tune = Array.new(48) { |at| [[79, 81, 83, 84, 86, 84, 83, 81][at % 8], at * 0.6, at * 0.6 + 0.55] }
          song = described_class.of(played([*beat, *tune, *tune.map { |pitch, *rest| [pitch + 12, *rest] }])).song
          found = song.tracks.first.map(&:last)
          expect(found.count { |pitch| pitch <= 86 }).to(be > 0.8 * found.size)
        end

        # A bell over every note of a tune, as loud as it. The basses between them keep the beat.
        it "takes for the tune what another arrangement holds under bells" do
          tune = Array.new(32) { |at| [[67, 69, 71, 72, 74, 72, 71, 69][at % 8], at * 1.2, at * 1.2 + 0.5] }
          bells = Array.new(32) { |at| [[82, 87][at % 2], at * 1.2, at * 1.2 + 0.5] }
          strings = tune.map { |pitch, start, _| [pitch - 12, start, start + 1.15, 0.7, 0.8] }
          soft = bells.map { |bell| [*bell, 0.5, 0.25] }
          beside = Ear.new(Listening.frames_of([*strings, *soft], length: 40.0))
          share = -> (reading) {
            found = reading.song.tracks.first
            found.count { |_, _, pitch| pitch.between?(67, 76) }.fdiv(found.size)
          }
          notes = played([*beat, *tune, *bells])
          expect(share.call(described_class.of(notes, beside:))).to(be > share.call(described_class.of(notes)) + 0.3)
        end

        it "keeps the first note where it was, at the very start" do
          notes = Array.new(64) { |at|
            Piano::Note.new(
              pitch: 60 + at % 5,
              start: at * 0.3,
              stop: at * 0.3 + 0.28,
              velocity: 80,
              begins: true,
              ends: true
            )
          }
          expect(described_class.of(notes).ear.starts(60).first).to(eq(0))
        end

        it "keeps the notes" do
          read = described_class.read(song).song
          expect(read.notes.map(&:last).uniq.sort).to(eq(song.notes.map(&:last).uniq.sort))
          expect(read.notes.size).to(be_within(10).of(song.notes.size))
        end
      end
    end
  end
end
