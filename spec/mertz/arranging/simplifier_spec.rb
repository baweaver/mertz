# typed: false
# frozen_string_literal: true

module Mertz
  module Arranging
    RSpec.describe Simplifier do
      # Eight measures of a tune over full chords that leap up and down the neck.
      let(:tab) do
        chords = [[40, 47, 52, 56, 59, 64], [45, 57, 61, 64, 69, 76]]
        notes = Array.new(32) { |beat|
          chords[beat % 2].map { |pitch| [beat * HALF, beat * HALF + HALF, pitch] }
        }
        lead = Array.new(32) { |beat| [beat * HALF, chords[beat % 2].max] }.to_h
        song = blank_song.with(tracks: [notes.flatten(1)], tempos: [[0.0, 160.0]])
        Converter
          .new(song, title: "x", octaves: false)
          .tab(tuning: "standard", markings: Markings.new(lead:))
      end

      def notes_in(tab) = tab.steps.sum { |step| step.shape.pitches.size }

      it "gets under the ceiling, and further under a lower one" do
        expect(tab.level).to be > 6
        medium, easy = [6, 3].map { |ceiling| Simplifier.new(tab, ceiling:).call }
        expect(medium.level).to be <= 6
        expect(easy.level).to be <= 3
        expect(notes_in(easy)).to be < notes_in(tab)
        expect(notes_in(tab) - notes_in(easy)).to be >= easy.shed
      end

      it "keeps the tune, in some octave" do
        easy = Simplifier.new(tab, ceiling: 3).call
        names = -> (from) { from.markings.lead.to_h { |tick, pitch| [tick, pitch % 12] } }
        expect(names[easy]).to eq(names[tab])
        easy.markings.lead.each do |tick, pitch|
          expect(easy.steps.find { |step| step.tick == tick }.shape.pitches.max).to eq(pitch)
        end
      end

      it "leaves alone what is easy enough" do
        simple = tab_of(Array.new(8) { |beat| [beat * BEAT, (beat + 1) * BEAT, 60 + beat % 3] })
        expect(Simplifier.new(simple, ceiling: 4).call).to equal(simple)
      end

      it "only sheds where it is hard" do
        easy = Array.new(16) { |beat| [beat * BEAT, (beat + 1) * BEAT, 64] }
        easy += Array.new(4) { |bar| [bar * BAR, (bar + 1) * BAR, 40] }
        hard = tab.steps.first(16).flat_map { |step|
          step.ends.map { |pitch, stop| [step.tick + 4 * BAR, stop + 4 * BAR, pitch] }
        }
        song = blank_song.with(tracks: [easy + hard], tempos: [[0.0, 160.0]])
        mixed = Converter.new(song, title: "x", octaves: false).tab(tuning: "standard")
        shed = Simplifier.new(mixed, ceiling: 3).call
        opening = -> (from) { from.steps.select { |step| step.tick < 3 * BAR }.map { |step| step.shape.pitches } }
        expect(shed.shed).to be_positive
        expect(opening[shed]).to eq(opening[mixed])
      end

      it "says where it stays hard, and how much slower would do" do
        leaps = Array.new(32) { |beat| [beat * BEAT, (beat + 1) * BEAT, beat.even? ? 45 : 76] }
        lead = leaps.to_h { |start, _, pitch| [start, pitch] }
        song = blank_song.with(tracks: [leaps], tempos: [[0.0, 200.0]])
        fast = Converter
          .new(song, title: "x", octaves: false)
          .tab(tuning: "standard", markings: Markings.new(lead:))
        simplifier = Simplifier.new(fast, ceiling: 1)
        easier = simplifier.call
        expect(simplifier.under?(easier)).to be(false)
        slower = simplifier.tempo_for(easier)
        expect(slower).to be_nil.or be_between(0.5, 0.9)
        expect(simplifier.stubborn(easier)).to all(be_between(1, 8))
      end
    end

    RSpec.describe Natural do
      it "says how hard the music is as written, and what a tab keeps" do
        full = tab_of(Array.new(8) { |beat| [beat * BEAT, (beat + 1) * BEAT, 60] })
        natural = Natural.of(full)
        expect(natural.kept(full)).to eq(1.0)
        expect(natural.to_s).to eq(full.grade.strain.round.to_s)
        expect(natural.with(strain: 61.2, out_of_reach: 0.17).to_s).to(
          eq(
            "61, with 17% of the notes out of reach"
          )
        )
      end
    end
  end
end
