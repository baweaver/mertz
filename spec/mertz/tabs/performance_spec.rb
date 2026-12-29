# typed: false
# frozen_string_literal: true

module Mertz
  module Tabs
    RSpec.describe Performance do
      let(:notes) { [[0, BAR, 45], [0, BAR, 60], [0, BAR, 72], [BEAT, BAR, 57], [BAR, 2 * BAR, 71]] }

      def tab(notes, lead: {}, **song)
        converter = Arranging::Converter.new(blank_song.with(tracks: [notes], **song), title: "x", octaves: false)
        cues = blank_song.with(tracks: [notes], **song).cues
        converter.tab(tuning: "standard", markings: Markings.new(lead:, cues:))
      end

      it "plays the tune loudest, then the bass, and what lies between softest" do
        played = described_class.new(tab(notes, lead: {0 => 72, BAR => 71}))
        loud = [72, 45, 60].map { |pitch| played.loudness(0, pitch:) }
        expect(loud).to eq([0.8, 0.8 * Performance::BASS, 0.8 * Performance::INNER])
        expect([72, 45, 60].map { |pitch| played.velocity(0, pitch:) }).to eq([80, 65, 54])
      end

      it "takes the highest note for the tune where nobody knows it, unless a higher one sounds on" do
        played = described_class.new(tab(notes))
        expect(played.velocity(0, pitch: 72)).to eq(80)
        expect(played.velocity(BEAT, pitch: 57)).to be < 60
      end

      it "gives the accompaniment its full sound before the tune comes in, but not in a short rest" do
        busy = Array.new(16) { |beat| [beat * BEAT, beat * BEAT + BEAT, 55 + beat % 2 * 5] }
        lead = {2 * BAR => 72, 3 * BAR => 72}
        played = described_class.new(tab([*busy, [2 * BAR, 2 * BAR + HALF, 72], [3 * BAR, 4 * BAR, 72]], lead:))
        expect(played.velocity(BAR, pitch: 55)).to eq(80)
        expect(played.velocity(2 * BAR + HALF, pitch: 55)).to be < 60
      end

      it "gives a second guitar no tune" do
        played = described_class.new(tab(notes), tune: false)
        expect(played.velocity(0, pitch: 72)).to eq(54)
      end

      it "keeps the dynamics of the score in proportion" do
        song = {dynamics: [[[0, "p"], [BAR, "ff"]]]}
        played = described_class.new(tab([[0, BAR, 72], [0, BAR, 45], [BAR, 2 * BAR, 72], [BAR, 2 * BAR, 45]], **song))
        quiet, loud = [0, BAR].map { |tick| [72, 45].map { |pitch| played.velocity(tick, pitch:) } }
        expect([quiet.first, loud.first]).to eq([49, 112])
        expect(quiet.last.fdiv(quiet.first)).to be_within(0.02).of(loud.last.fdiv(loud.first))
      end

      it "gets louder through a crescendo" do
        line = Array.new(8) { |beat| [beat * BEAT, beat * BEAT + BEAT, 60 + beat] }
        song = {dynamics: [[[0, "p"], [2 * BAR, "f"]]], hairpins: [[0, "crescendo"], [2 * BAR, "stop"]]}
        played = described_class.new(tab([*line, [2 * BAR, 3 * BAR, 72]], **song))
        firsts = [[0, 60], [BAR, 64], [2 * BAR, 72]].map { |tick, pitch| played.velocity(tick, pitch:) }
        expect(firsts).to eq([49, 72, 96])
      end

      it "stresses the first beat, though not of a pickup" do
        line = Array.new(9) { |beat| [beat * BEAT, beat * BEAT + BEAT, 60 + beat % 2] }
        whole = described_class.new(tab(line))
        expect(whole.velocity(0, pitch: 60)).to be > whole.velocity(2 * BEAT, pitch: 60)
        upbeat = described_class.new(tab(line, pickup: BEAT))
        expect(upbeat.velocity(BEAT, pitch: 61)).to be > upbeat.velocity(0, pitch: 60)
      end

      it "keeps a repeated note of the tune as loud as the others" do
        line = Array.new(4) { |bar| [bar * BAR, bar * BAR + BAR, 67] }
        same = Array.new(4) { |beat| [beat * BEAT, beat * BEAT + BEAT, 67] }
        played = described_class.new(tab([*same, *line.drop(1)]))
        expect(played.velocity(BAR, pitch: 67)).to eq(80)
      end
    end
  end
end
