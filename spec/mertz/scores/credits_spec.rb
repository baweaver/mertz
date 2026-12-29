# typed: false
# frozen_string_literal: true

module Mertz
  module Scores
    RSpec.describe Credits do
      def credits(xml) = Credits.of(REXML::Document.new("<score-partwise>#{xml}</score-partwise>"))

      it "calls a song by its own name, and not by that of its collection" do
        found = credits(
          "<work><work-title>8 Lieder, Op.14</work-title></work><movement-title>Sehnsucht</movement-title>" \
            "<identification><creator type=\"lyricist\">Somebody</creator>" \
            "<creator type=\"composer\">Johannes\n Brahms</creator></identification>"
        )
        expect([found.title, found.composer]).to eq(["Sehnsucht", "Johannes Brahms"])
      end

      it "goes by what is printed where nobody filled in the title" do
        found = credits(
          "<work><work-title>Title</work-title></work>" \
            "<identification><creator type=\"composer\">Composer</creator></identification>" \
            "<credit><credit-type>title</credit-type><credit-words>Waltz</credit-words></credit>" \
            "<credit><credit-type>composer</credit-type><credit-words>Edvard Grieg</credit-words></credit>"
        )
        expect([found.title, found.composer]).to eq(["Waltz", "Edvard Grieg"])
      end

      it "stays with a score that has its repeats written out, and so does the whole with a part of it" do
        xml = signed("|:", ":|").sub(/<part-list/, "<movement-title>Waltz</movement-title><part-list")
        Tempfile.create(["waltz", ".musicxml"]) do |file|
          file.write(xml)
          file.close
          source = Source.open(file.path)
          expect([source.repeats.nil?, source.heading, source.at_tempo(60.0).heading]).to eq([false, "Waltz", "Waltz"])
          expect([source.passage(1..1).heading, source.passage(1..1).whole]).to eq(["Waltz", source.song])
        end
      end

      it "has none for a score that doesn't say, or has the name of a file" do
        expect(credits("").title).to be_nil
        expect(credits("<movement-title>op12 no2.mscz</movement-title>").title).to be_nil
      end
    end
  end
end
