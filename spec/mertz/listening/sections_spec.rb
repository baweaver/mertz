# typed: false
# frozen_string_literal: true

module Mertz
  module Listening
    RSpec.describe Sections do
      # A bass and a chord on the first of every so many steps, and a scale over it.
      def pattern(from:, step:, count:, measure:)
        Array
          .new(count) do |index|
            start = from + index * step
            tune = [[[72, 74, 76, 77, 79, 77, 76, 74][index % 8], start, start + step, 0.9, 0.8]]
            low = [40, 45, 43, 47][index / measure % 4]
            chord = [low, low + 12, low + 19].map { |pitch| [pitch, start, start + step * 3, 0.95, 0.8] }
            (index % measure).zero? ? tune + chord : tune
          end
          .flatten(1)
      end

      def reading(notes, length:, **) = Sections::Reading.new(Listening.frames_of(notes, length:), **)

      # Threes at one speed, and then fours at another.
      let(:two_parts) do
        [
          *pattern(from: 0.0, step: 0.2, count: 120, measure: 6),
          *pattern(from: 24.0, step: 0.25, count: 96, measure: 8)
        ]
      end

      it "finds each part's own speed and meter" do
        parts = reading(two_parts, length: 48.0).parts
        expect(parts.first.meter.to_s).to(eq("6/8"))
        expect(parts.last.meter.to_s).to(eq("4/4"))
        expect(parts.first.section.length).to(be_within(0.01).of(0.2))
        expect(parts.last.section.length).to(be_within(0.01).of(0.25))
      end

      it "writes the tune in a part of its own, with every note" do
        song = reading(pattern(from: 0.0, step: 0.2, count: 120, measure: 6), length: 25.0).song
        tune, others = song.tracks
        expect(tune.map(&:last).uniq.sort).to(eq([72, 74, 76, 77, 79]))
        expect(tune.size).to(be > 110)
        expect(others.count { |_, _, pitch| pitch >= 72 }).to(be <= 1)
      end

      it "evens out lengths, so that a tune played loosely is joined" do
        random = Random.new(2)
        loose = pattern(from: 0.0, step: 0.25, count: 96, measure: 8).map { |pitch, start, stop, *rest|
          [pitch, start, pitch > 70 ? stop - random.rand(0.0..0.12) : stop, *rest]
        }
        tune = reading(loose, length: 24.0).song.tracks.first
        gaps = tune.each_cons(2).map { |one, other| other.first - one[1] }
        expect(gaps.count(0)).to(be > 0.9 * gaps.size)
        expect(tune.map { |start, stop, _| (stop - start) % 12 }.uniq).to(eq([0]))
      end

      it "starts at the first beat, even with a note that was heard before it" do
        grid = reading(pattern(from: 0.0, step: 0.25, count: 96, measure: 8), length: 24.0).grid
        expect(grid.tick_of(-0.5)).to(eq(0))
      end

      it "tells a tune from the louder chords under it" do
        tune = [67, 69, 71, 72, 71, 69, 67, 65] * 4
        sung = tune.each_with_index.map { |pitch, at| [pitch, at * 0.5, at * 0.5 + 0.5, 0.7, 0.6] }
        chords = Array.new(64) { |at| [48, 52, 60].map { |pitch| [pitch, at * 0.25, at * 0.25 + 0.2, 0.75, 0.6] } }
        found = reading([*sung, *chords.flatten(1)], length: 17.0).song.tracks.first.map(&:last)
        expect(found.count { |pitch| tune.include?(pitch) }).to(be > 0.9 * found.size)
      end

      it "hears a quiet note that grows on the beat, and not one that only rings" do
        beat = pattern(from: 0.0, step: 0.2, count: 120, measure: 6)
        ear = -> (note) { Sections::Ear.new(Listening.frames_of([*beat, note], length: 25.0)).starts(60) }
        expect(ear.call([60, 10.0, 10.4, 0.25, 0.4]).size).to(eq(1))
        expect(ear.call([60, 10.0, 10.4, 0.25, 0.2])).to(be_empty)
      end

      # Four quick notes up to each of these times.
      def flourishes(*times, attack: 0.9)
        times.flat_map { |time|
          [56, 61, 63, 68].each_with_index.map { |pitch, index|
            [pitch, time - 0.07 * (3 - index), time + 0.5, attack, 0.8]
          }
        }
      end

      it "keeps every note of a flourish that comes back, in rhythm" do
        beat = pattern(from: 0.0, step: 0.25, count: 96, measure: 8)
        tune = reading([*beat, *flourishes(5.0, 11.0, 17.0)], length: 24.0).song.tracks.first
        ticks = tune.select { |_, _, pitch| [56, 61, 63, 68].include?(pitch) }.map(&:first).each_slice(4).to_a
        expect(ticks.map { |run| run.each_cons(2).map { |one, other| other - one } }).to(eq([[6, 6, 6]] * 3))
        expect(ticks.map { |run| run.last % Arranging::EIGHTH }).to(all(eq(0)))
      end

      it "doesn't believe in a flourish that is played once" do
        beat = pattern(from: 0.0, step: 0.25, count: 96, measure: 8)
        song = reading([*beat, *flourishes(11.0)], length: 24.0).song
        expect(song.notes.count { |start, _, _| (start % 12).positive? }).to(eq(0))
      end

      it "believes in one that another recording has too, in another key" do
        beat = pattern(from: 0.0, step: 0.25, count: 96, measure: 8)
        notes = [*beat, *flourishes(11.0)]
        higher = notes.map { |pitch, *rest| [pitch + 2, *rest] }
        beside = Sections::Ear.new(Listening.frames_of(higher, length: 24.0))
        quick = reading(notes, length: 24.0, beside:).song.notes.count { |start, _, _| (start % 12).positive? }
        expect(quick).to(be_positive)
      end

      it "leaves out a soft note that has nothing to do with the music around it" do
        beat = pattern(from: 0.0, step: 0.25, count: 96, measure: 8)
        pitches = -> (loudness) { reading([*beat, [61, 11.0, 11.5, 0.7, loudness]], length: 24.0).notes.map(&:pitch) }
        expect(pitches.call(0.4)).not_to(include(61))
        expect(pitches.call(0.7)).to(include(61))
      end

      it "doesn't take a soft rolled chord for a flourish, or put a low one in the tune" do
        beat = pattern(from: 0.0, step: 0.25, count: 96, measure: 8)
        low = -> (attack) {
          [42, 49, 54, 58].each_with_index.map { |pitch, index| [pitch, 10.79 + 0.07 * index, 11.5, attack, 0.8] }
        }
        tunes = [0.3, 0.9].map { |attack| reading([*beat, *low.call(attack)], length: 24.0).song.tracks.first }
        expect(tunes.map { |tune| tune.map(&:last).min }).to(all(be >= 72))
      end

      it "keeps the top of an octave that is struck" do
        beat = pattern(from: 0.0, step: 0.25, count: 96, measure: 8).reject { |pitch, start, *|
          pitch > 70 && start == 11.0
        }
        both = [[68, 11.0, 11.4, 0.9, 0.9], [80, 11.0, 11.4, 0.7, 0.6]]
        expect(reading([*beat, *both], length: 24.0).notes.map(&:pitch)).to(include(80))
      end

      it "writes loudness as dynamics" do
        notes = pattern(from: 0.0, step: 0.25, count: 96, measure: 8)
        loudness = Sections::Loudness.new(Array.new(240) { |slice| slice < 120 ? 0.02 : 0.2 })
        song = reading(notes, length: 24.0, loudness:).song
        soft, loud = song.dynamics.first.map(&:last).values_at(0, -1)
        names = Sections::Loudness::NAMES
        expect(names.index(loud)).to(be > names.index(soft))
      end

      it "starts with the music, and not with the silence before it" do
        notes = pattern(from: 6.0, step: 0.25, count: 72, measure: 8)
        expect(reading(notes, length: 25.0).song.notes.map(&:first).min).to(be < Arranging::BAR)
      end

      describe "a tab of a recording" do
        let(:heard) { reading(pattern(from: 0.0, step: 0.25, count: 128, measure: 8), length: 33.0) }
        let(:song) { heard.song }

        def tab_from(song) = Arranging::Solo::Reducer.new(song, title: "Heard", tune: :voice).call

        it "can be asked whether a note is there" do
          tab = tab_from(song)
          witness = Sections::Witness.for(heard, tab:)
          tick, pitch = tab.markings.lead.to_a[20]
          expect(witness.there?(tick, pitch:)).to(be(true))
          expect(witness.there?(tick, pitch: pitch + 1)).to(be(false))
        end

        it "gets dead space filled with what was heard, and nothing else" do
          empty = -> (tick) { tick.between?(8 * Arranging::BEAT, 11 * Arranging::BEAT) }
          tracks = song.tracks.map { |track| track.reject { |start, _, _| empty.call(start) } }
          holed = Arranging::Midi::Song.new(tracks:, tempos: song.tempos, meters: song.meters, keys: song.keys)
          tab = tab_from(holed)
          witness = Sections::Witness.for(heard, tab:)
          oddities = Arranging::Oddities.in(tab, witness:)
          expect(oddities.map(&:kind)).to(include(:dead_space))
          mended = Sections::Mender.new(heard, witness:).call(holed, oddities:)
          back = mended.notes - holed.notes
          expect(back).not_to(be_empty)
          expect(back.map(&:last) - song.notes.map(&:last)).to(be_empty)
        end

        # Nothing in it comes back, so the wrong place is really wrong.
        let(:varied) do
          random = Random.new(4)
          start = 0.0
          Array
            .new(150) {
              start += [0.25, 0.25, 0.5, 0.75].sample(random:)
              [[random.rand(60..79), start, start + 0.4, 0.9, 0.8], [random.rand(40..52), start, start + 0.5, 0.9, 0.8]]
            }
            .flatten(1)
        end

        it "carries more of it than a tab that lost half" do
          heard = reading(varied, length: 70.0)
          moments = Arranging::Oddities.moments(tab_from(heard.song))
          moments = moments.map { |one|
            one.class.new(tick: one.tick, seconds: heard.grid.time_at(one.tick), measure: one.measure, notes: one.notes)
          }
          whole = Sections::Likeness.new(moments, ear: heard.ear).score
          half = Sections::Likeness.new(moments.each_slice(2).map(&:first), ear: heard.ear).score
          expect(whole).to(be > half)
        end

        it "is said to lie too low if it does" do
          tab = tab_from(song)
          down = tab.replaced(tab.steps, lead: tab.markings.lead.transform_values { |pitch| pitch - 24 })
          expect(Sections::Contrast.new(down, reading: heard).call.join).to(include("below the recording"))
        end
      end
    end
  end
end
