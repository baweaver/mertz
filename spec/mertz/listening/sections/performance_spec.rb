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

        it "moves notes that a guitar doesn't have by octaves" do
          low = song.tracks.last.map { |start, stop, pitch| [start, stop, pitch - 24] }
          deep = Songs::Midi::Song.new(
            tracks: [song.tracks.first, low],
            tempos: song.tempos,
            meters: song.meters,
            keys: song.keys
          )
          basses = described_class.read(deep).song.notes.map(&:last).select { |pitch| pitch < 60 }
          expect(basses.map { |pitch| pitch % 12 }.uniq).to(match_array([4, 9, 7, 11]))
          expect(basses.min).to(be >= 38)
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
