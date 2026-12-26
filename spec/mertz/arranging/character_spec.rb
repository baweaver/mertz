# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    RSpec.describe Character do
      # A chord over and over with a scale on top, in C.
      def song(third:, step:, bpm: 90.0, bars: 16, quiet: nil)
        scale = [72, 74, 72 + third, 77, 79, 77, 72 + third, 74]
        tune = (0...bars * 192).step(step).map.with_index { |tick, index| [tick, tick + step, scale[index % 8]] }
        chords = Array
          .new(bars) { |bar| [48, 48 + third, 55].map { |pitch| [bar * 192, bar * 192 + 192, pitch] } }
          .flatten(1)
        if quiet
          tune = tune.map { |start, stop, pitch| [start, stop, quiet&.cover?(start / 192) ? pitch : pitch - 12] }
        end

        Midi::Song.new(
          tracks: [tune, chords],
          tempos: [[0.0, bpm]],
          meters: [[0, 4, 4]],
          keys: [[0.0, third == 4 ? 0 : -3]]
        )
      end

      it "tells major from minor, and busy from calm" do
        names = [[4, 12, 140.0], [4, 48, 60.0], [3, 48, 60.0], [3, 12, 140.0]].map { |third, step, bpm|
          described_class.new(song(third:, step:, bpm:)).name
        }
        expect(names).to(eq(%i[bright mellow somber stormy]))
      end

      it "doesn't go by a tempo that nobody wrote" do
        slow = song(third: 3, step: 48, bpm: 60.0)
        fast = Midi::Song.new(
          tracks: slow.tracks.map { |track| track.map { |start, stop, pitch| [start * 2, stop * 2, pitch] } },
          tempos: [[0.0, 120.0]],
          meters: slow.meters,
          keys: slow.keys
        )
        lively = [slow, fast].map { |one| described_class.new(one, written: false).lively }
        expect(lively.first).to(be_within(0.01).of(lively.last))
      end

      it "finds the measures that everything leads to" do
        climax = described_class.new(song(third: 3, step: 48, quiet: 9..12)).climax
        expect(climax).to(eq(9 * 192...13 * 192))
      end

      it "lets a tune lie lower in a somber piece than in a bright one" do
        rooms = %i[bright mellow somber].map { |name| described_class::MANNERS[name].room }
        expect(rooms).to(eq(rooms.sort.reverse))
      end
    end

    RSpec.describe Smoothing::VoiceLeading do
      let(:tune) { [[0, 96, 72], [96, 192, 74], [192, 288, 76]] }
      let(:voices) { described_class.new(tune) }

      it "moves a voice as little as the chord allows" do
        chords = [[0, 4, 7], [5, 9, 0], [7, 11, 2], [0, 4, 7]]
        line = chords.each_with_index.map { |chord, index| voices.middle(index * 48, chord:) }
        expect(line.each_cons(2).map { |one, other| (one - other).abs }.max).to(be <= 3)
      end

      it "keeps the voices apart" do
        bass = voices.bass(0, chord: [0, 4, 7])
        middle = voices.middle(0, chord: [0, 4, 7])
        expect(middle - bass).to(be >= 7)
        expect(tune.first.last - middle).to(be >= 3)
      end

      it "doesn't let the bass run along with the tune in octaves" do
        voices.heard_bass(0, 48)
        expect((74 - voices.bass(96, chord: [2, 5, 9])) % 12).not_to(eq(0))
      end
    end
  end
end
