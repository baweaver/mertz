# typed: false
# frozen_string_literal: true

module Mertz
  module Tabs
    RSpec.describe Hairpins do
      def tab(hairpins, words: [])
        notes = Array.new(32) { |beat| [beat * BEAT, beat * BEAT + BEAT, 60 + beat % 5] }
        song = blank_song.with(tracks: [notes], hairpins:, words:)
        Arranging::Converter.call(song, title: "x", tuning: "standard")
      end

      # Two measures of 100 points each, from 0.
      def line(tab, first: 0)
        tab.measures[first, 2].each_with_index.map do |measure, index|
          box = Page::Box.new(measure:, onsets: [], lead: 0.0, width: 100.0, rests: [])
          [box, index * 100.0]
        end
      end

      def parts(tab, first: 0, words: [])
        words = words.map { |x| Page::Word.new(said: "cresc.", x:, size: 9) }
        described_class.new(tab).parts(line(tab, first:), words:, scale: 1.0) { 30.0 }
      end

      let(:growing) { tab([[HALF, "crescendo"], [3 * BAR, "stop"]]) }

      it "goes on from one line to the next" do
        one, other = [0, 2].map { |first| parts(growing, first:).first }
        expect([one.stretch, other.stretch]).to eq([[50, 200], [0, 100]])
        expect(one.openings.first).to eq(0)
        expect(one.openings.last).to eq(other.openings.first)
        expect(other.openings.last).to eq(1)
      end

      it "makes room for words, and goes if there is none" do
        expect(parts(growing, words: [45.0]).first.stretch).to eq([79, 200])
        expect(parts(growing, words: [120.0]).first.stretch).to eq([50, 116])
        expect(parts(growing, words: [50.0, 90.0])).to be_empty
      end

      it "closes with a diminuendo" do
        expect(parts(tab([[0, "diminuendo"], [BAR, "stop"]])).first.openings).to eq([1, 0])
      end

      it "takes no room on the page" do
        plain, marked = [tab([]), growing].map { |one| Page.new(one).to_pdf }
        expect(marked.scan(%r{/Type /Page\b}).size).to eq(plain.scan(%r{/Type /Page\b}).size)
        expect(marked.size).to be > plain.size
      end

      it "has a start and a stop for each hairpin in MusicXML" do
        page = REXML::Document.new(tab([[HALF, "crescendo"], [7 * BAR, "diminuendo"]]).musicxml)
        wedges = page.get_elements("//wedge").map { |wedge| wedge.attributes["type"] }
        expect(wedges).to eq(%w[crescendo stop diminuendo stop])
      end
    end
  end
end
