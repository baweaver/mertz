# typed: false
# frozen_string_literal: true

module Mertz
  module Songs
    RSpec.describe "a score with a measure split at a repeat" do
      # Three beats, two, one, and three again, all in 3/4.
      let(:score) do
        note = "<note><pitch><step>C</step><octave>4</octave></pitch><duration>1</duration>" \
          "<voice>1</voice><type>quarter</type></note>"
        opening = "<attributes><divisions>1</divisions><time><beats>3</beats>" \
          "<beat-type>4</beat-type></time></attributes>"
        measures = [3, 2, 1, 3].each_with_index.map { |beats, index|
          "<measure number='#{index + 1}'>#{opening if index.zero?}#{note * beats}</measure>"
        }
        "<score-partwise version='3.1'><part-list><score-part id='P1'><part-name>x</part-name>" \
          "</score-part></part-list><part id='P1'>#{measures.join}</part></score-partwise>"
      end

      it "keeps every barline" do
        in_folder do |folder|
          path = File.join(folder, "split.musicxml")
          File.write(path, score)
          source = Source.open(path)
          measures = Arranging::Converter
            .new(source.song, title: "x", pickup: source.pickup)
            .tab(tuning: "standard")
            .measures
          expect(measures.map { |measure| measure.start / BEAT }).to eq([0, 3, 5, 6])
        end
      end
    end
  end
end
