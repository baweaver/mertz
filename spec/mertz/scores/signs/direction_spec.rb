# typed: false
# frozen_string_literal: true

module Mertz
  module Scores
    class Signs
      RSpec.describe Direction do
        def said(words) = Direction.new(words:, symbols: [], asked: [])

        it "knows the ways to write a jump" do
          jumps = ["D.C. al Fine", "D. C.", "Da Capo", "D.S. al Coda", "dal segno"].map { |words|
            jump = said(words).jump(3)
            [jump.to_segno, jump.aim]
          }
          expect(jumps).to eq([[false, :fine], [false, nil], [false, nil], [true, :coda], [true, nil]])
        end

        it "takes Fine and Coda only where they stand alone" do
          expect(["Fine", "FINE.", "rit. al fine"].map { |words| said(words).fine? }).to eq([true, true, false])
          expect(["Coda", "To Coda"].map { |words| said(words).coda? }).to eq([true, false])
          expect(said("To Coda").to_coda?).to be(true)
        end

        it "reads what the playback is told, unless that is no" do
          read = -> (text) { Direction.read(REXML::Document.new(text).root) }
          expect(read.("<direction><sound dacapo='yes'/></direction>").jump(0)).not_to be_nil
          expect(read.("<sound dacapo='no'/>").jump(0)).to be_nil
        end
      end
    end
  end
end
