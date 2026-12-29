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

      it "finds the same key in a hurry" do
        path = File.expand_path("../../../corpus/schumann-foreign-lands-op15-no1.mid", __dir__)
        found = Voices::FoundTune.split(Source.open(path).song)
        slow, quick = [false, true].map { |quick| Solo::Reducer.new(found, title: "x", tune: :line, quick:).setting }
        expect(quick).to eq(slow)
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

      it "keeps bells above a tune that somebody gave it" do
        tune = Array.new(4) { |bar| [bar * BAR, (bar + 1) * BAR, 60] }
        bells = Array.new(16) { |beat| [beat * BEAT, (beat + 1) * BEAT, beat.even? ? 76 : 72] }
        source = blank_song.with(tracks: [tune, bells])
        tab = Solo::Reducer.new(source, title: "x", tune: :line).call(tuning: "standard", transpose: 0)
        high = tab.steps.count { |step| step.shape.pitches.max > 65 }
        expect(high).to be >= 12
      end

      # What lies under a tune in standard tuning, from the pitches at each beat.
      def support_of(tune, under, measures: under.map(&:first).max / BAR + 1)
        lines = [tune, under].map { |notes|
          notes.map { |start, stop, pitch| Solo::Sounding.new(start:, stop:, pitch:) }
        }
        played = lines.last.sort_by { |note| [note.start, -note.pitch] }
        Solo::Support.new(
          lines.first,
          played:,
          measures: Songs::Measure.count([[0, 4, 4]], finish: measures * BAR),
          shift: 0,
          lowest: 40,
          reach: Solo::Reach.new("standard"),
          homes: [0] * played.size
        )
      end

      it "puts no inner note under the bass that sounds" do
        # C3 rings under A3. B4 only fits between them as B2, and A4 as A2, where it doubles the tune.
        inner = [71, 69].map { |pitch|
          support = support_of([[0, BAR, 57]], [[0, BAR, 48], [BEAT, 2 * BEAT, pitch]])
          support.inner(most: 3).map { |note, _| note.pitch }
        }
        expect(inner).to eq([[], [45]])
      end

      it "starts a measure on the bass as it was written, though those around it have to go up" do
        # A2, and then D2, which this guitar has not got.
        under = (0...4).flat_map { |bar|
          [[0, 45], [1, 38], [2, 38], [3, 38]].map { |beat, pitch|
            [bar * BAR + beat * BEAT, bar * BAR + (beat + 1) * BEAT, pitch]
          }
        }
        bass = support_of([[0, 4 * BAR, 67]], under).bass
        expect(bass.select { |note| (note.start % BAR).zero? }.map(&:pitch).uniq).to eq([45])
      end

      it "lifts the bass of a measure that is out of reach, though those around it stay" do
        tune = [67, 71, 67].each_with_index.map { |pitch, bar| [bar * BAR, (bar + 1) * BAR, pitch] }
        under = Array.new(12) { |beat| [beat * BEAT, (beat + 1) * BEAT, beat == 4 ? 43 : 45] }
        under[3], under[5] = [3 * BEAT, 4 * BEAT, 50], [5 * BEAT, 6 * BEAT, 50]
        expect(Solo::Reach.new("standard").both?(43, 71)).to be(false)
        expect(support_of(tune, under).bass.find { |note| note.start == BAR }.pitch).to eq(55)
      end

      it "gives the bass of a measure up last, and not for a voice" do
        support = support_of([[0, 2 * BAR, 72]], [[0, BEAT, 45], [BEAT, 2 * BEAT, 45]])
        first, second = support.bass
        expect(support.bass_price(first)).to be > support.bass_price(second)
        expect(support.voices.keys).not_to include([0, first.pitch])
      end

      it "tunes the sixth string to D for a tune in D with low basses on it" do
        tune = [74, 78, 81, 78].each_with_index.map { |pitch, bar| [bar * BAR, (bar + 1) * BAR, pitch] }
        bass = [38, 43, 45, 38].each_with_index.map { |pitch, bar| [bar * BAR, (bar + 1) * BAR, pitch] }
        source = blank_song.with(tracks: [tune, bass], keys: [[0.0, 2]])
        reducer = Solo::Reducer.new(source, title: "x", tune: :top)
        expect(reducer.setting(transpose: 0).first).to eq("drop-d")
      end

      it "keeps the tune where no hand can play all of a chord" do
        # G#2, G#3 and E5: the one in the middle is the tune.
        notes = [[0, BAR, 44], [0, BAR, 56], [0, BAR, 76]]
        tab = Converter.new(blank_song.with(tracks: [notes]), title: "x", octaves: false).tab(
          tuning: "standard",
          constraints: Guitar::Constraints.new(
            held: Set[[0, 56]],
            tune: Set[[0, 56]],
            soft: {[0, 44] => 50, [0, 76] => 20}
          )
        )
        expect(tab.steps.first.shape.pitches).to eq([44, 56])
      end

      it "tries the key that a song was written in, and doesn't choose a low one for its open strings" do
        # In B flat, as high as people like it. Six half steps down there are more open strings.
        reducer = Solo::Reducer.new(
          blank_song.with(tracks: [[[0, BAR, 70]]], keys: [[0.0, -2]]),
          title: "x",
          tune: :line
        )
        tried = []
        allow(reducer).to(
          receive(:worth) { |tuning:, shift:|
            tried << shift
            tuning == "standard" ? -shift.abs : -99
          }
        )
        expect(reducer.setting).to eq(["standard", 0])
        worth = -> (pitch) {
          line = [Solo::Sounding.new(start: 0, stop: BAR, pitch:)]
          attempt = Solo::Attempt.allocate
          attempt.instance_variable_set(:@tune, line)
          reducer.send(:tune_worth, attempt)
        }
        expect(reducer.send(:open_worth, 20.0)).to be < reducer.send(:open_worth, 26.0)
        expect(reducer.send(:open_worth, 26.0)).to eq(reducer.send(:open_worth, 40.0))
        expect(worth.call(70)).to be > worth.call(64)
        expect(worth.call(78)).to be > worth.call(83)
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

      it "takes the easier of two keys for a singer that are about as good, and only looks where it may choose" do
        tried = []
        allow(Grading::Abrsm).to(receive(:estimate)) { |tab|
          tried << [tab.result.tuning, tab.result.transpose]
          tab.result.transpose.zero? ? 7.0 : 3.0
        }
        reducer = Solo::Reducer.new(song, title: "x", tune: :voice)
        expect(reducer.call.result.transpose).not_to eq(0)
        expect(reducer.call(tuning: "standard", transpose: 0).result.transpose).to eq(0)
        tried.clear
        Solo::Reducer.new(song, title: "x", tune: :top).call
        expect(tried).to be_empty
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

      it "keeps a tune in the left hand where it is, with the chords that repeat above it" do
        chords = Array.new(8) { |at| [at * BEAT + 24, (at + 1) * BEAT, 67] }
        tune = [50, 49, 50, 52, 54, 55, 57, 59, 59, 57, 55, 54, 52, 54, 55, 57].each_with_index.map { |pitch, at|
          [at * 24, (at + 1) * 24, pitch]
        }
        source = blank_song.with(tracks: [chords, tune])
        expect(Solo::Division.new(source, kind: :top).tune.map(&:pitch)).to eq(tune.map(&:last))
        tab = Solo::Reducer.new(source, title: "x", tune: :top).call(tuning: "standard", transpose: 0)
        expect(tab.markings.lead.values).to eq(tune.map(&:last))
        expect(tab.steps.flat_map { |step| step.shape.pitches }).to include(67)
      end

      it "takes the tune of the left hand between two verses, and leaves the voice alone" do
        verse = [[0, BAR, 69]]
        again = [[4 * BAR, 5 * BAR, 71]]
        chords = Array.new(20) { |at| [at * BEAT + 24, (at + 1) * BEAT, 67] }
        low = [50, 49, 50, 52, 54, 55, 57, 59, 59, 57, 55, 54, 52, 54, 55, 57].cycle.first(40).each_with_index.map { |
            pitch,
            at
          |
          [at * 24, (at + 1) * 24, pitch]
        }
        voices = Solo::Division.new(blank_song.with(tracks: [verse + again, chords, low]), kind: :voice)
        between = low.select { |start, _, _| start.between?(BAR, 4 * BAR - 1) }
        expect(voices.tune.map(&:pitch)).to eq([69, *between.map(&:last), 71])
        expect(voices.still.map(&:first)).to all(be_between(BAR, 4 * BAR))
      end

      it "puts chords under such a tune that would lie too high over it" do
        chords = Array.new(8) { |at| [at * BEAT + 24, (at + 1) * BEAT, 76] }
        tune = [62, 61, 62, 64, 66, 67, 69, 71, 71, 69, 67, 66, 64, 66, 67, 69].each_with_index.map { |pitch, at|
          [at * 24, (at + 1) * 24, pitch]
        }
        source = blank_song.with(tracks: [chords, tune])
        tab = Solo::Reducer.new(source, title: "x", tune: :top).call(tuning: "standard", transpose: 0)
        expect(tab.markings.lead.values).to eq(tune.map(&:last))
        expect(tab.steps.map { |step| step.shape.pitches.sort }).to include([64, 71])
      end

      it "goes on with the tune under its own last note, but not with one inner note" do
        held = [0, 2 * BAR, 72]
        under = [67, 69, 71].each_with_index.map { |pitch, at| [BAR + at * BEAT, BAR + (at + 1) * BEAT, pitch] }
        tune = -> (notes) {
          Solo::Division.new(blank_song.with(tracks: [[held, *notes]]), kind: :top).tune.map(&:pitch)
        }
        expect(tune.call(under)).to eq([72, 67, 69, 71])
        expect(tune.call(under.first(1))).to eq([72])
      end

      it "takes the higher of two notes that a singer may choose from" do
        voice = [[0, BEAT, 67], [BEAT, 2 * BEAT, 69], [BEAT, 2 * BEAT, 77], [2 * BEAT, BAR, 76], [2 * BEAT, BAR, 64]]
        tracks = [voice, [[0, BAR, 48]]]
        expect(Solo::Division.new(blank_song.with(tracks:), kind: :voice).tune.map(&:pitch)).to eq([67, 77, 76])
      end

      it "stays with the voice where that takes a breath, and not where it rests for longer" do
        chords = Array.new(8) { |at| [at * BEAT, (at + 1) * BEAT, 79] }
        tune = -> (voice) {
          Solo::Division.new(blank_song.with(tracks: [voice, chords]), kind: :voice).tune.map(&:pitch)
        }
        expect(tune.call([[0, 3 * BEAT, 67], [4 * BEAT, 8 * BEAT, 69]])).to eq([67, 69])
        expect(tune.call([[0, 2 * BEAT, 67], [4 * BEAT, 8 * BEAT, 69]])).to eq([67, 79, 79, 69])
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
