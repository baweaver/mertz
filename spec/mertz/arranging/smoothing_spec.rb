# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    RSpec.describe Smoothing do
      # An eighth-note scale with one note of another voice in it, over a bare chord.
      let(:song) do
        scale = [60, 62, 64, 65, 67, 65, 64, 62]
        tune = Array.new(32) { |index| [index * 24, index * 24 + 20, scale[index % 8]] }
        tune[12] = [12 * 24, 12 * 24 + 20, 88]
        tune[20] = [20 * 24, 20 * 24 + 20, tune[20].last + 12]
        chords = Array.new(4) { |bar| [55, 64].map { |pitch| [bar * 192 + 48, bar * 192 + 72, pitch] } }.flatten(1)
        Midi::Song.new(
          tracks: [tune, chords],
          tempos: [[0.0, 90.0]],
          meters: [[0, 4, 4]],
          keys: [[0.0, 0]]
        )
      end

      def adapted(freedom) = described_class.new(freedom:).call(song).tracks

      it "changes nothing without freedom" do
        expect(described_class.new(freedom: 0.0).call(song)).to(be(song))
      end

      it "takes other voices out of the tune, mends its octave and joins it" do
        tune, = adapted(0.8)
        expect(tune.each_cons(2).map { |one, other| (one.last - other.last).abs }.max).to(be <= 5)
        expect(tune.each_cons(2).count { |one, other| one[1] == other.first }).to(eq(tune.size - 1))
        # The phrase comes back, so its first time mends the others.
        expect(tune.size).to(eq(32))
      end

      it "puts a bass where every measure starts, from the chord that was heard" do
        _, others = adapted(0.8)
        bass = others.select { |start, _, pitch| (start % 192).zero? && pitch < 52 }
        expect(bass.size).to(eq(4))
        expect(others.map { |_, _, pitch| pitch % 12 } - song.notes.map { |_, _, pitch| pitch % 12 }).to(be_empty)
      end

      it "keeps moving where the music would stop, and more so with more freedom" do
        still = Midi::Song.new(
          tracks: [song.tracks.first.first(8), [[192, 384, 48], [192, 384, 55], [192, 384, 64]]],
          tempos: song.tempos,
          meters: song.meters,
          keys: song.keys
        )
        counts = [0.0, 0.4, 1.0].map { |freedom|
          described_class.new(freedom:).call(still).notes.map(&:first).uniq.count { |start| start > 192 }
        }
        expect(counts.first).to(eq(0))
        expect(counts.last).to(be > 2)
        expect(counts).to(eq(counts.sort))
      end

      it "plays a phrase that comes back as it was the first time" do
        first = [60, 62, 64, 65, 67, 65, 64, 62]
        heard = [first, [55, 57, 59, 60, 62, 60, 59, 57], [60, 62, 64, 65, 67, 69, 64, 62]]
        tune = heard.each_with_index.flat_map { |bar, index|
          bar.each_with_index.map { |pitch, note| [index * 192 + note * 24, index * 192 + note * 24 + 24, pitch] }
        }
        again = Midi::Song.new(
          tracks: [tune, [[0, 576, 48]]],
          tempos: song.tempos,
          meters: song.meters,
          keys: song.keys
        )
        line, = described_class.new(freedom: 0.8).call(again).tracks
        expect(line.last(8).map(&:last)).to(eq(first))
      end

      it "puts a tune that nobody sings higher than one that somebody does" do
        low = Midi::Song.new(
          tracks: song.tracks.map { |track| track.map { |start, stop, pitch| [start, stop, pitch - 5] } },
          tempos: song.tempos,
          meters: song.meters,
          keys: [[0.0, 1]]
        )
        smooth = described_class.new(freedom: 0.8).call(low)
        middle = -> (tune) {
          Solo::Reducer
            .new(smooth, title: "High", tune:)
            .call(transpose: 0, tuning: "standard")
            .markings
            .lead
            .values
            .sort[16]
        }
        expect(middle.call(:line)).to(be > middle.call(:voice))
      end

      it "leaves a tune without jumps, also where it rests and in an easier version" do
        rests = song.tracks.first.reject { |start, _, _| start.between?(200, 330) }
        broken = Midi::Song.new(
          tracks: [rests, song.tracks.last],
          tempos: song.tempos,
          meters: song.meters,
          keys: song.keys
        )
        tab = Solo::Reducer.new(described_class.new(freedom: 0.8).call(broken), title: "Whole", tune: :line).call
        lighter = Simplifier.new(tab, ceiling: 2, keep_height: true).call
        [tab, lighter].each { |one|
          line = one.markings.lead.sort.map(&:last)
          expect(line.each_cons(2).map { |from, to| (from - to).abs }.max).to(be < 10)
        }
      end

      it "makes heard music more musical, and more so with more freedom" do
        score = lambda { |freedom|
          smoothed = described_class.new(freedom:).call(song)
          tab = Solo::Reducer.new(smoothed, title: "Smooth", tune: :voice).call(transpose: 0, tuning: "standard")
          Musicality.of(tab).score
        }
        expect(score.call(0.8)).to(be > score.call(0.0) + 15)
      end
    end
  end
end
