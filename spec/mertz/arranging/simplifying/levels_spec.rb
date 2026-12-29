# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    module Simplifying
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
          grades = tabs.map { |tab| Grading::Abrsm.estimate(tab) }
          expect(levels.keys.first).to eq(:main)
          expect(levels).to have_key(:full)
          expect(grades).to eq(grades.sort.reverse)
        end

        # A slow tune at frets 14 to 17.
        let(:high) do
          notes = Array.new(16) { |beat| [beat * BEAT, (beat + 1) * BEAT, 78 + beat % 4] }
          lead = notes.to_h { |start, _, pitch| [start, pitch] }
          song = blank_song.with(tracks: [notes], tempos: [[0.0, 40.0]])
          converter = Converter.new(song, title: "x", octaves: false)
          converter.tab(tuning: "standard", markings: Tabs::Markings.new(lead:))
        end

        it "brings a tune down that stays too high, however easy it is" do
          levels = Levels.new(high).call
          expect(levels[:main].markings.lead.values.max).to eq(81 - 12)
          expect(levels[:full]).to be(high)
        end

        it "leaves a tune in the octaves that were chosen for it" do
          tops = [true, false].map { |placed| Levels.new(high, most: 9.0, placed:).main.markings.lead.values.max }
          expect(tops).to eq([81, 69])
        end

        it "has no passage in the main version where the hand never rests" do
          chords = [[46, 58, 62, 70], [51, 63, 67, 75], [49, 61, 65, 73]]
          notes = Array.new(32) { |at| chords[at % 3].map { |pitch| [at * EIGHTH, (at + 1) * EIGHTH, pitch] } }
          lead = notes.to_h { |struck| [struck.first.first, struck.last.last] }
          converter = Converter.new(
            blank_song.with(tracks: [notes.flatten(1)], tempos: [[0.0, 100.0]]),
            title: "x",
            octaves: false
          )
          busy = converter.tab(tuning: "standard", markings: Tabs::Markings.new(lead:))
          main = Levels.new(busy, most: 9.0, placed: true).main
          expect([busy, main].map { |tab| Guitar::Grips.new(tab.steps, clock: tab.clock).over.any? }).to(
            eq([true, false])
          )
          expect(main.markings.lead).to eq(lead)
        end

        it "leaves out of the main version what the hand has no time for, however easy the rest is" do
          notes = (0...16).flat_map { |at|
            [
              [at * BEAT, at * BEAT + 12, 76],
              [at * BEAT, at * BEAT + 12, 60],
              [at * BEAT + 12, (at + 1) * BEAT, 72],
              [at * BEAT + 12, (at + 1) * BEAT, 57]
            ]
          }
          lead = notes.select { |_, _, pitch| pitch >= 72 }.to_h { |start, _, pitch| [start, pitch] }
          song = blank_song.with(tracks: [notes], tempos: [[0.0, 120.0]])
          full = Converter
            .new(song, title: "x", octaves: false)
            .tab(tuning: "standard", markings: Tabs::Markings.new(lead:))
          main = Levels.new(full, most: 9.0, placed: true).main
          expect([full, main].map { |tab| Guitar::Haste.in(tab.steps, clock: tab.clock).any? }).to(eq([true, false]))
          expect(main.markings.lead).to eq(lead)
        end

        describe "with a run that is too quick to pluck" do
          # Three notes of a scale on each beat, up and down.
          let(:full) {
            run = [72, 74, 76, 77, 79, 81, 83, 84]
            notes = Array.new(64) { |at| [at * 12, (at + 1) * 12, (run + run.reverse)[at % 16]] }
            song = blank_song.with(tracks: [notes], tempos: [[0.0, 130.0]])
            lead = notes.to_h { |start, _, pitch| [start, pitch] }
            Converter
              .new(song, title: "x", octaves: false)
              .tab(tuning: "standard", markings: Tabs::Markings.new(lead:))
          }

          it "slurs it, and plucks fewer notes without slurs" do
            main, plain = [true, false].map { |slurs| Levels.new(full, most: 9.0, placed: true, slurs:).main }
            expect(main.markings.slurs).not_to(be_empty)
            expect(plain.markings.slurs).to(be_empty)
            expect(main.spans.size).to(be > plain.spans.size)
            expect([main, plain].flat_map { |tab| Guitar::Haste.of(tab) }).to(be_empty)
          end

          it "does without them where that keeps more" do
            levels = Levels.new(full, most: 9.0, placed: true)
            allow(levels).to(receive(:fullest).and_return(full.excerpt(1..2)))
            expect(levels.main.spans.size).to(
              eq(Levels.new(full, most: 9.0, placed: true, slurs: false).main.spans.size)
            )
          end
        end

        it "gives one version of what is easy already" do
          easy = tab_of([[0, 48, 45], [48, 96, 60], [96, 144, 57]])
          expect(Levels.new(easy).call.keys).to eq([:main])
          expect(Grading::Abrsm.name(easy)).to match(/\Aabout ABRSM Grade [12]\z/)
        end
      end
    end
  end
end
