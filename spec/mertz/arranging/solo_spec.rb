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
        piece = Solo::Piece.of(blank_song.with(tracks: [tune, bass]), title: "x", tune: :voice, pickup: 0.0)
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
        expect(notes.call(5.0)).to be >= notes.call(nil)
      end

      it "doesn't double a tune that is by itself" do
        tune = [67, 65, 64, 62].each_with_index.map { |pitch, index| [index * BEAT, (index + 1) * BEAT, pitch] }
        source = blank_song.with(tracks: [tune])
        tab = Solo::Reducer.new(source, title: "x", tune: :top).call(tuning: "standard", transpose: 0)
        expect(tab.steps.map { |step| step.shape.pitches }).to eq([[67], [65], [64], [62]])
      end

      it "keeps a dissonance next to its neighbor" do
        tune, *under = [67, 60, 59, 45].map { |pitch| Solo::Sounding.new(start: 0, stop: BAR, pitch:) }
        measures = Measure.count([[0, 4, 4]], finish: BAR)
        support = Solo::Support.new(
          [tune],
          played: [tune, *under],
          measures:,
          shift: 0,
          lowest: 40,
          reach: Solo::Reach.new("standard")
        )
        expect(support.inner(most: 3).map { |note, _| note.pitch }).to contain_exactly(59, 60)
      end

      it "shares the notes between two guitars" do
        first, second = Solo::Reducer.new(song, title: "x", tune: :voice).duet(tuning: "standard", transpose: 0)
        expect(first.markings.lead.keys).to eq([0, BAR, 3 * BAR])
        expect(second.steps.map(&:tick)).to include(2 * BAR)
        expect(first.steps.flat_map { |step| step.shape.pitches }.min).to be > second.steps.first.shape.pitches.min
      end

      it "doesn't take the accompaniment for a tune where the voice rests" do
        voices = Solo::Voices.new(song, kind: :voice)
        expect(voices.tune.map(&:start)).to eq([0, BAR, 3 * BAR])
      end

      it "finds a slow tune over triplets" do
        slow = [[0, BAR, 67], [BAR, 2 * BAR, 69]]
        quick = Array.new(24) { |index| [index * 16, (index + 1) * 16, 72] }
        voices = Solo::Voices.new(blank_song.with(tracks: [slow, quick]), kind: :slow)
        expect(voices.tune.map(&:pitch)).to eq([67, 69])
      end

      it "changes octave only where the tune breathes" do
        # Two measures of quick notes on either side of a rest, three octaves apart.
        line = [[0, 60], [2 * BAR, 96]].flat_map { |from, pitch|
          Array.new(14) { |index|
            [from + index * EIGHTH, from + (index + 1) * EIGHTH, pitch]
          }
        }
        source = blank_song.with(tracks: [line])
        piece = Solo::Piece.of(source, title: "x", tune: :top, pickup: 0.0)
        octaves = Solo::Octaves.new(piece.voices, measures: piece.measures, shift: 0, lowest: 40)
        expect(octaves.changes.map(&:first)).to eq([0, 2 * BAR])
      end
    end

    RSpec.describe Levels do
      let(:full) do
        chords = [[45, 52, 57, 60, 64], [41, 53, 57, 60, 77]]
        notes = Array.new(48) { |index|
          chords[index % 2].map { |pitch| [index * EIGHTH, (index + 1) * EIGHTH, pitch] }
        }
        tab_of(notes.flatten(1), octaves: false)
      end

      it "goes from full to easy" do
        levels = Levels.new(full).call
        tabs = %i[full main easy].filter_map { |name| levels[name] }
        grades = tabs.map { |tab| Abrsm.estimate(tab) }
        expect(levels.keys.first).to eq(:main)
        expect(levels).to have_key(:full)
        expect(grades).to eq(grades.sort.reverse)
      end

      it "brings a tune down that stays too high, however easy it is" do
        notes = Array.new(16) { |beat| [beat * BEAT, (beat + 1) * BEAT, 78 + beat % 4] }
        lead = notes.to_h { |start, _, pitch| [start, pitch] }
        song = blank_song.with(tracks: [notes], tempos: [[0.0, 40.0]])
        converter = Converter.new(song, title: "x", octaves: false)
        high = converter.tab(tuning: "standard", markings: Markings.new(lead:))
        levels = Levels.new(high).call
        expect(levels[:main].markings.lead.values.max).to eq(81 - 12)
        expect(levels[:full]).to be(high)
      end

      it "gives one version of what is easy already" do
        easy = tab_of([[0, 48, 45], [48, 96, 60], [96, 144, 57]])
        expect(Levels.new(easy).call.keys).to eq([:main])
        expect(Abrsm.name(easy)).to match(/\Aabout ABRSM Grade [12]\z/)
      end
    end

    RSpec.describe Midi::Song do
      let(:song) do
        notes = Array.new(4) { |bar| [bar * BAR, (bar + 1) * BAR + 24, 60 + bar] }
        blank_song.with(
          tracks: [notes],
          tempos: [[0.0, 60.0], [BAR.to_f, 90.0], [3.0 * BAR, 120.0]],
          dynamics: [[[0, "p"], [2 * BAR + 48, "f"]]],
          words: [[0, "Lento"], [2 * BAR, "dolce"]]
        )
      end

      it "cuts measures out, with what still holds when they start" do
        part = Source.new(title: "x", song:).excerpt(3..3).song
        expect(part.notes).to eq([[0, BAR, 62]])
        expect(part.tempos).to eq([[0.0, 90.0]])
        expect(part.dynamics).to eq([[[0, "p"], [48, "f"]]])
        expect(part.words).to eq([[0, "dolce"]])
      end

      it "says when there are no such measures" do
        source = Source.new(title: "x", song:)
        expect { source.excerpt(9..12) }.to raise_error(Error, /no measures 9-12/)
      end

      it "knows the note it is at home on" do
        scale = [57, 59, 60, 62, 64, 65, 68, 69].each_with_index.map { |pitch, index|
          [index * BEAT, (index + 1) * BEAT, pitch]
        }
        expect(blank_song.with(tracks: [scale], keys: [[0.0, 0]]).home).to eq(9)
      end
    end
  end
end
