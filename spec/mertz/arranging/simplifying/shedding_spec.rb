# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Simplifying
      RSpec.describe Shedding do
        # A bass, a chord and a tune on every beat of two measures.
        let(:tab) {
          tab_of(
            (0...8).flat_map { |beat| [45, 52, 57, 64].map { |pitch| [beat * BEAT, beat * BEAT + BEAT, pitch] } }
          )
        }
        let(:shedding) {
          described_class.new(tab, allowance: Allowance.new(tab, ceiling: 10, highlights: []), keep_height: true)
        }

        def pitches = shedding.call(down: 0).group_by(&:start).transform_values { |notes| notes.map(&:pitch).sort }

        it "keeps everything until a measure has a level" do
          expect(shedding.call(down: 0).size).to(eq(shedding.total))
        end

        it "takes the highest note of each beat for the tune, counted from the barline" do
          pitches = [64, 67, 60, 69, 62, 71, 64]
          notes = pitches.each_with_index.map { |pitch, at| [at * EIGHTH, at * EIGHTH + EIGHTH, pitch] }
          late = blank_song.with(tracks: [notes]).with_pickup(0.5)
          tab = Converter.new(late, title: "x", octaves: false).tab(tuning: "standard")
          shedding = described_class.new(
            tab,
            allowance: Allowance.new(tab, ceiling: 10, highlights: []),
            keep_height: true
          )
          expect(shedding.send(:tops).values).to(eq([64, 67, 69, 71]))
        end

        # What is left of a chord on every beat of two measures, with the first of them at a level.
        def left_of(chord, level: 0, down: 0, least: 0)
          tab = tab_of((0...8).flat_map { |beat| chord.map { |pitch| [beat * BEAT, beat * BEAT + BEAT, pitch] } })
          shedding = described_class.new(
            tab,
            allowance: Allowance.new(tab, ceiling: 10, highlights: []),
            keep_height: true,
            way: Way.new(least:)
          )
          tab.measures.each { |measure| shedding.levels[measure] = level }
          shedding.call(down:).group_by(&:start).transform_values { |notes| notes.map(&:pitch).sort }
        end

        it "puts nothing under the bass when the tune goes down an octave" do
          expect(left_of([45, 55, 64], level: 0, down: OCTAVE)[0]).to(eq([45, 52]))
        end

        it "takes whatever a measure begins with for a bass, however high" do
          expect(left_of([55, 62, 71], level: described_class::INNER).values_at(0, BEAT)).to(eq([[55, 71], [71]]))
        end

        it "keeps a third that comes back, and the one of the last chord for good" do
          expect(left_of([40, 55, 64], level: described_class::DOUBLINGS)[BEAT]).to(eq([40, 55, 64]))
          expect(left_of([45, 60, 64], level: described_class::INNER).values_at(0, 7 * BEAT)).to(
            eq([[45, 64], [45, 60, 64]])
          )
        end

        it "keeps the third of a new chord, and one between two notes with the same name, where all chords have less" do
          inner = described_class::INNER
          expect(left_of([45, 52, 61, 69], least: inner)[BEAT]).to(eq([45, 61, 69]))
          expect(left_of([45, 60, 64], least: inner).values_at(0, BEAT)).to(eq([[45, 60, 64], [45, 64]]))
          expect(left_of([45, 52, 61, 69], level: inner)[BEAT]).to(eq([45, 69]))
        end

        it "keeps the last chord where it is off the beat, at every level" do
          # The end of Tchaikovsky's Old French Song: a G, and G minor a sixteenth later.
          song = [
            [0, BEAT, 45],
            [0, BEAT, 69],
            [BEAT, BEAT + 12, 67],
            *[43, 58, 67].map { |one| [BEAT + 12, BAR, one] }
          ]
          tab = tab_of(song)
          allowance = Allowance.new(tab, ceiling: 10, highlights: [])
          last = (0..described_class::LAST).to_a.product(Way::PACES).map { |least, pace|
            shedding = described_class.new(tab, allowance:, keep_height: true, way: Way.new(least:, pace:))
            shedding.call(down: 0).select { |note| note.start == BEAT + 12 }.map(&:pitch).sort
          }
          expect(last.uniq).to(eq([[43, 58, 67]]))
        end

        it "lets a third stand on E3, and none lower than D3" do
          expect(left_of([52, 55, 64], level: 0)[0]).to(eq([52, 55, 64]))
          expect(left_of([45, 48, 64], level: 0)[0]).to(eq([45, 64]))
        end

        # Chords between the notes of a tune, which holds its last one.
        def pulsing
          chords = (0...8).flat_map { |at| [55, 59].map { |pitch| [at * BEAT + 24, at * BEAT + 48, pitch] } }
          sung = [*0..3].map { |beat| [beat * BEAT, (beat + 1) * BEAT, 64] } +
            [[BAR, 2 * BAR, 67], [2 * BAR, 3 * BAR, 64]]
          song = blank_song.with(tracks: [(chords + sung).sort])
          lead = sung.to_h { |start, _, pitch| [start, pitch] }
          tab = Converter
            .new(song, title: "x", octaves: false)
            .tab(tuning: "standard", markings: Tabs::Markings.new(lead:))
          described_class.new(tab, allowance: Allowance.new(tab, ceiling: 10, highlights: []), keep_height: true)
        end

        def between(level, tick:)
          shedding = pulsing
          shedding.instance_variable_get(:@tab).measures.each { |measure| shedding.levels[measure] = level }
          shedding.call(down: 0).select { |note| note.start == tick }.map(&:pitch)
        end

        it "thins a chord out to one note before its moment goes" do
          expect(between(described_class::INNER, tick: 24)).to(eq([59]))
          expect(between(described_class::BASS_OFF_BEAT, tick: 24)).to(be_empty)
        end

        it "keeps what moves under a note that the tune holds" do
          expect(between(described_class::LAST, tick: BAR + 72)).to(eq([59]))
        end

        it "brings what accompanies a phrase down with it, but not under the bass" do
          notes = (0...8).flat_map { |beat|
            [[45, 0], [81, 0], [76, 24]].map { |pitch, at| [beat * BEAT + at, beat * BEAT + 48, pitch] }
          }
          lead = (0...8).to_h { |beat| [beat * BEAT, 81] }
          tab = Converter.new(blank_song.with(tracks: [notes.sort]), title: "x", octaves: false)
          tab = tab.tab(tuning: "standard", markings: Tabs::Markings.new(lead:))
          shedding = described_class.new(
            tab,
            allowance: Allowance.new(tab, ceiling: 4, highlights: []),
            keep_height: false
          )
          expect(shedding.call(down: 0).map(&:pitch).uniq).to(contain_exactly(45, 69, 64))
        end

        # A bell between the beats over a held tune, and a last note of the tune, at a step of shedding.
        def bells(**way)
          notes = [[0, BAR, 60], *Array.new(4) { |beat| [beat * BEAT + 24, beat * BEAT + 48, 72] }]
          over = notes.drop(1).to_set { |start, _, pitch| [start, pitch] }
          notes << [BAR, 2 * BAR, 60]
          tab = Converter
            .new(blank_song.with(tracks: [notes]), title: "x", octaves: false)
            .tab(tuning: "standard", markings: Tabs::Markings.new(lead: {0 => 60, BAR => 60}, over:))
          allowance = Allowance.new(tab, ceiling: 10, highlights: [])
          described_class.new(tab, allowance:, keep_height: true, way: Way.new(**way)).call(down: 0).count { |note|
            note.pitch == 72
          }
        end

        it "keeps what goes on over the tune, unless everything only plays on the beats" do
          expect(bells(least: described_class::BASS_AFTER_FIRST)).to(eq(4))
          expect(bells(pace: :beats)).to(eq(0))
        end

        # Four measures of sixteenths under a tune in quarter notes, with a chord on each beat.
        def running(**way)
          tune = (0...16).map { |beat| [beat * BEAT, beat * BEAT + BEAT, 69 + beat % 3] }
          under = (0...64).flat_map { |at|
            (at % 4).zero? ? [45, 52, 60].map { |pitch| [at * 12, at * 12 + 12, pitch] } : [[at * 12, at * 12 + 12, 57]]
          }
          song = blank_song.with(tracks: [(tune + under).sort])
          lead = tune.to_h { |start, _, pitch| [start, pitch] }
          tab = Converter
            .new(song, title: "x", octaves: false)
            .tab(tuning: "standard", markings: Tabs::Markings.new(lead:))
          allowance = Allowance.new(tab, ceiling: 10, highlights: [])
          shedding = described_class.new(tab, allowance:, keep_height: true, way: Way.new(**way))
          shedding.call(down: 0).group_by(&:start).transform_values { |notes| notes.map(&:pitch).sort }
        end

        it "strikes tune and accompaniment together only on the strong beats, and loses no moment" do
          expect(running(apart: true).slice(0, 12, BEAT, 2 * BEAT)).to(
            eq({0 => [45, 52, 60, 69], 12 => [57], BEAT => [70], 2 * BEAT => [45, 52, 60, 71]})
          )
          expect(running(apart: true).size).to(eq(64))
        end

        it "leaves the third under the tune where the chord only comes after the bass" do
          tune = (0...3).map { |beat| [beat * BEAT, beat * BEAT + BEAT, 76] }
          under = [
            [0, BEAT, 45],
            *[1, 2].product([57, 61]).map { |beat, pitch| [beat * BEAT, beat * BEAT + BEAT, pitch] }
          ]
          song = blank_song.with(tracks: [(tune + under + [[3 * BEAT, 4 * BEAT, 76]]).sort], meters: [[0, 3, 4]])
          markings = Tabs::Markings.new(lead: (0..3).to_h { |beat| [beat * BEAT, 76] })
          tab = Converter.new(song, title: "x", octaves: false).tab(tuning: "standard", markings:)
          allowance = Allowance.new(tab, ceiling: 10, highlights: [])
          shedding = described_class.new(tab, allowance:, keep_height: true, way: Way.new(apart: true))
          struck = shedding.call(down: 0).group_by(&:start).transform_values { |notes| notes.map(&:pitch).sort }
          expect(struck.values_at(0, BEAT, 2 * BEAT)).to(eq([[45, 76], [61, 76], [76]]))
        end

        # The last note always stays.
        it "has the accompaniment on the eighth notes or on the beats" do
          expect(%i[written eighths beats].map { |pace| running(pace:).size }).to(eq([64, 33, 17]))
        end

        it "takes out what is left of a figure" do
          shedding = pulsing
          whole = shedding.call(down: 0).to_set(&:start)
          expect(shedding.even(whole)).to(be(false))

          expect(shedding.even(whole - [24, 72])).to(be(true))
          expect(whole - shedding.call(down: 0).map(&:start)).to(eq(Set[120, 168]))
        end

        it "sheds the inner notes of that measure and then its bass, and never the tune" do
          first = tab.measures.first
          shedding.levels[first] = described_class::INNER
          expect(pitches.values_at(0, 4 * BEAT)).to(eq([[45, 64], [45, 52, 57, 64]]))

          shedding.levels[first] = described_class::BASS_AFTER_FIRST
          expect(pitches.values_at(0, BEAT)).to(eq([[45, 64], [64]]))

          shedding.restore
          expect(shedding.levels).to(be_empty)
        end
      end
    end
  end
end
