# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    RSpec.describe Solo do
      # A voice that rests in the third of four measures, over chords and a bass.
      def song(voice: [72, 74, nil, 76])
        sung = voice.each_with_index.filter_map { |pitch, bar|
          [bar * BAR, (bar + 1) * BAR, pitch] if pitch
        }
        chords = Array.new(16) { |beat|
          [52, 55, 60].map { |pitch| [beat * BEAT, (beat + 1) * BEAT, pitch] }
        }
        bass = Array.new(4) { |bar| [bar * BAR, (bar + 1) * BAR, 36] }
        blank_song.with(tracks: [sung, chords.flatten(1), bass], keys: [[0.0, 0]])
      end

      def tab_from(source, **options)
        Solo::Reducer.new(source, title: "x", tune: :voice).call(tuning: "standard", **options)
      end

      it "keeps every note the voice sings, in one octave" do
        tab = tab_from(song, transpose: 0)
        struck = tab.steps.to_h { |step| [step.tick, step.shape.pitches] }
        sung = [[0, 72], [BAR, 74], [3 * BAR, 76]]
        moved = sung.map { |tick, pitch| struck.fetch(tick).max - pitch }
        expect(moved.uniq.size).to eq(1)
        expect(moved.first % OCTAVE).to eq(0)
      end

      it "puts a bass under it, in range" do
        first = tab_from(song, transpose: 0).steps.first.shape.pitches
        expect(first.min % OCTAVE).to eq(0)
        expect(first.min).to be_between(40, 52)
      end

      it "finds a key by itself, with the tune no higher than fret 15" do
        tab = tab_from(song)
        expect(tab.steps.flat_map { |step| step.shape.frets }.max).to be <= 15
      end

      it "keeps the shape of a bass line that goes below the lowest string" do
        # G F E D C B, which a guitar has no room for in the octave it is written in.
        falling = [43, 41, 40, 38, 36, 35]
        bass = falling.each_with_index.map { |pitch, index|
          [index * BEAT, (index + 1) * BEAT, pitch]
        }
        tune = [[0, 6 * BEAT, 79]]
        piece = Solo::Piece.of(blank_song.with(tracks: [tune, bass]), title: "x", tune: :voice)
        line = Solo::Attempt.new(piece, tuning: "standard", shift: 0).support.bass.map(&:pitch)
        expect(line.each_cons(2).map { |one, other| other - one }).to eq([-2, -1, -2, -2, -1])
        expect(line.min).to be >= 40
      end

      it "lifts a bass to where the hand is, if it can't reach it under the tune" do
        reach = Solo::Reach.new("standard")
        expect([reach.both?(41, 74), reach.both?(53, 74), reach.both?(40, 74)]).to eq([false, true, true])
        tune = Array.new(8) { |bar| [bar * BAR, (bar + 1) * BAR, 74] }
        bass = Array.new(8) { |bar| [bar * BAR, (bar + 1) * BAR, 41] }
        source = blank_song.with(tracks: [tune, bass])
        tab = Solo::Reducer.new(source, title: "x", tune: :line).call(tuning: "standard", transpose: 0)
        expect(tab.steps.map { |step| step.shape.pitches }.uniq).to eq([[53, 74]])
      end

      it "is as full as it may be hard, for a song that was made for a guitar" do
        notes = -> (most) {
          tab = Solo::Reducer.new(song, title: "x", tune: :voice, most:).call(tuning: "standard", transpose: 0)
          tab.steps.sum { |step| step.shape.pitches.size }
        }
        expect(notes.call(Solo::Reducer::PLAYABLE)).to be >= notes.call(nil)
      end

      it "doesn't double a tune that is by itself" do
        tune = [67, 65, 64, 62].each_with_index.map { |pitch, index| [index * BEAT, (index + 1) * BEAT, pitch] }
        source = blank_song.with(tracks: [tune])
        tab = Solo::Reducer.new(source, title: "x", tune: :top).call(tuning: "standard", transpose: 0)
        expect(tab.steps.map { |step| step.shape.pitches }).to eq([[67], [65], [64], [62]])
      end

      it "keeps a dissonance next to its neighbor" do
        tune, *under = [67, 60, 59, 45].map { |pitch| Solo::Sounding.new(start: 0, stop: BAR, pitch:) }
        measures = Songs::Measure.count([[0, 4, 4]], finish: BAR)
        support = Solo::Support.new(
          [tune],
          played: [tune, *under],
          measures:,
          shift: 0,
          lowest: 40,
          reach: Solo::Reach.new("standard"),
          homes: [0] * 4
        )
        expect(support.inner(most: 3).map { |note, _| note.pitch }).to contain_exactly(59, 60)
      end

      it "shares the notes between two guitars" do
        first, second = Solo::Reducer.new(song, title: "x", tune: :voice).duet(tuning: "standard", transpose: 0)
        expect(first.markings.lead.keys).to eq([0, BAR, 3 * BAR])
        expect(second.steps.map(&:tick)).to include(2 * BAR)
        expect(first.steps.flat_map { |step| step.shape.pitches }.min).to be > second.steps.first.shape.pitches.min
      end

      it "says when a second guitar has nothing to play" do
        source = blank_song.with(tracks: [[[0, 48, 67], [48, 96, 69], [96, 192, 71]]])
        reducer = Solo::Reducer.new(source, title: "x", tune: :top)
        expect { reducer.duet(tuning: "standard", transpose: 0) }.to raise_error(Error, /second guitar/)
      end

      # Two of the prices are the same, and a third might be some day.
      it "tells a voice from what costs as much" do
        lines = -> { tab_from(song, transpose: 0).markings.lines }
        usual = lines.call
        stub_const("Mertz::Arranging::Solo::Support::PRICES", Solo::Support::PRICES.merge(new: 12))
        expect(lines.call).to eq(usual)
      end

      it "doesn't take the accompaniment for a tune where the voice rests" do
        voices = Solo::Division.new(song, kind: :voice)
        expect(voices.tune.map(&:start)).to eq([0, BAR, 3 * BAR])
      end

      it "finds a slow tune over triplets" do
        slow = [[0, BAR, 67], [BAR, 2 * BAR, 69]]
        quick = Array.new(24) { |index| [index * 16, (index + 1) * 16, 72] }
        voices = Solo::Division.new(blank_song.with(tracks: [slow, quick]), kind: :slow)
        expect(voices.tune.map(&:pitch)).to eq([67, 69])
      end

      it "finds a slow tune over triplets after a pickup of an eighth" do
        slow = Array.new(8) { |at| [24 + at * BEAT, 24 + (at + 1) * BEAT, 67 + at % 3] }
        quick = Array.new(24) { |at| [24 + at * 16, 24 + at * 16 + (at % 3 == 1 ? 30 : 15), [60, 84, 64][at % 3]] }
        source = blank_song.with(tracks: [slow + quick]).with_pickup(0.5)
        expect(Solo::Division.new(source, kind: :slow).tune.map(&:pitch)).to eq(slow.map(&:last))
      end

      it "takes no quarter note in 6/8 for a triplet" do
        line = [[0, 48, 67], [48, 72, 69], [72, 96, 71], [96, 144, 72]]
        source = blank_song.with(tracks: [line], meters: [[0, 6, 8]])
        expect(Solo::Division.new(source, kind: :slow).tune.map(&:start)).to eq([0, 48, 72, 96])
      end

      # When each guitar plays, over eighths in the chords and one long note of the tune.
      def shared(from: 0, meter: [4, 4])
        length = BAR * meter.first / meter.last
        chords = (0...length).step(EIGHTH).flat_map { |at|
          [55, 60, 64].map { |one| [from + at, from + at + EIGHTH, one] }
        }
        tracks = [[[from, from + length, 76]], chords, [[from, from + length, 40]]]
        source = blank_song.with(tracks:, meters: [[0, *meter]]).with_pickup(from.fdiv(BEAT))
        tabs = Solo::Reducer.new(source, title: "x", tune: :voice).duet(tuning: "standard", transpose: 0)
        tabs.map { |tab| tab.steps.map { |step| step.tick - from } }
      end

      it "gives the first guitar notes on the beats, also after a pickup and in 6/8" do
        expect(shared.first).to include(48, 96)
        expect(shared.first - [0, 48, 96, 144]).to be_empty
        expect(shared(from: 24)).to eq(shared)
        first, second = shared(meter: [6, 8])
        expect(first - [0, 72]).to be_empty
        expect(second).to include(48, 96)
      end

      it "changes octave only where the tune breathes" do
        # Two measures of quick notes on either side of a rest, three octaves apart.
        line = [[0, 60], [2 * BAR, 96]].flat_map { |from, pitch|
          Array.new(14) { |index|
            [from + index * EIGHTH, from + (index + 1) * EIGHTH, pitch]
          }
        }
        source = blank_song.with(tracks: [line])
        piece = Solo::Piece.of(source, title: "x", tune: :top)
        octaves = Solo::Octaves.new(piece.voices, measures: piece.measures, shift: 0, lowest: 40)
        expect(octaves.changes.map(&:first)).to eq([0, 2 * BAR])
      end
    end
  end
end
