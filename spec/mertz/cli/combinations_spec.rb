# typed: false
# frozen_string_literal: true

module Mertz
  RSpec.describe CLI::Combinations do
    include CLIHelpers

    [
      %w[--levels --practice],
      %w[--levels --duet],
      %w[--practice --duet],
      %w[--segments --practice],
      %w[--segments --duet],
      %w[--levels --odd],
      %w[--segments --odd],
      %w[--practice --odd],
      %w[--duet --odd],
      ["--levels", "--difficulty", "1"],
      ["--segments", "--difficulty", "1"],
      ["--piano", "--bpm", "60"],
      ["--sections", "--no-piano"],
      ["--sections", "--meter", "3/4"],
      ["--plan", "--tune", "top"],
      ["--plan", "--duet"],
      ["--piano", "--capo", "2"],
      ["--tremolo", "--capo", "2"],
      ["--harmonics", "--capo", "2"]
    ].each do |options|
      it "names both of #{options.join(" ")}, and opens nothing" do
        allow(Source).to receive(:open)
        words = options.flat_map { |word| word == "--plan" ? [word, "a.yml"] : [word] }
        names = options.grep(/\A--/)
        expect(run("a.mid", *words)).to eq([1, "", "#{names.first} and #{names.last} don't go together\n"])
        expect(Source).not_to have_received(:open)
      end
    end

    it "says which option a command has no use for" do
      expect(run("voicings", "C", "--duet").last).to include("--duet does nothing with mertz voicings")
      expect(run("a.mid", "--limit", "3").last).to include("--limit does nothing for the tab of a song")
      expect(run("scale", "C", "-o", "a.txt").last).to include("--out does nothing with mertz scale")
    end

    it "says which words are too many" do
      expect(run("a.mid", "b.mid").last).to include("one song at a time", "b.mid")
      expect(run("harmonize", "C", "D", "E").last).to include("no use for D E")
    end

    it "prints a tab or data, and not both" do
      expect(run("a.mid", "-o", "-", "--json").last).to eq("-o - and --json don't go together\n")
    end

    it "has a use for every option somewhere" do
      options = CLI::Options.new
      switches = CLI::OptionReader.new(options).parser.to_a.join.scan(/--(?:\[no-\])?([a-z]+)/).flatten.uniq
      used = [*described_class::COMMANDS.values.flatten, *described_class::SONG, "json"]
      expect(used - switches).to be_empty
      expect(used).to include("against", "strategy", "rhythm")
    end
  end
end
