# typed: false
# frozen_string_literal: true

module Mertz
  RSpec.describe CLI::OptionReader do
    def read(*words)
      options = CLI::Options.new
      described_class.new(options).parser.parse(words)
      options
    end

    {
      %w[--bpm -5] => "--bpm goes from 10 to 600",
      %w[--bpm 700] => "--bpm goes from 10 to 600",
      %w[--bpm 0] => "--bpm goes from 10 to 600",
      %w[--capo -3] => "--capo goes from 0 to 12",
      %w[--capo 30] => "--capo goes from 0 to 12",
      %w[--pickup -2] => "--pickup can't be less than 0",
      %w[--transpose 99] => "--transpose goes from -36 to 36",
      %w[--difficulty 11] => "--difficulty goes from 1 to 10",
      %w[--difficulty easy] => "--difficulty can be a number from 1 to 10, playable or full",
      %w[--limit -1] => "--limit can't be less than 1",
      %w[--voices 0] => "--voices goes from 1 to 6",
      %w[--stretch 0] => "--stretch goes from 0.5 to 2.0",
      %w[--meter 0/4] => "--meter has from 1 to 32 beats",
      %w[--measures 9-3] => "9-3 isn't measures such as 45-52"
    }.each do |words, problem|
      it "turns down #{words.join(" ")}" do
        expect { read(*words) }.to raise_error(Error, problem)
      end
    end

    it "takes a number or a word for how hard it may be" do
      expect(%w[4 playable full].map { |level| read("--difficulty", level).difficulty }).to eq([4, :playable, :full])
    end

    it "keeps what was given, and which options those were" do
      options = read("--bpm", "72", "-o", "a.txt", "--meter", "6/8")
      expect([options.bpm, options.files, options.meter]).to eq([72.0, ["a.txt"], [6, 8]])
      expect(options.given).to eq(Set["bpm", "out", "meter"])
    end
  end
end
