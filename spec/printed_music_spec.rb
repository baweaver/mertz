# frozen_string_literal: true

# From a page to a tab, with the real models and pages whose notes are known. It takes `mertz setup`, and is left out
# where the models aren't there. On GitHub it always runs, so that it can't be left out without anyone noticing.
module Mertz
  RSpec.describe "Printed music", if: Scanning::Files.new.here? || ENV.key?("CI") do
    include CLIHelpers

    folder = File.expand_path("fixtures/printed", __dir__)

    def sixteenth = BEAT / 4.0

    # The bars of a song, each with its notes: when they start in 16ths from the first beat, and their names.
    def bars(song, by: 0)
      song.measures.map do |measure|
        notes = song.notes.select { |start, _, _| start.round >= measure.start && start.round < measure.stop }
        notes.map { |start, _, pitch| [((start - measure.start) / sixteenth).round, pitch + by] }.uniq.sort
      end
    end

    # The share of the notes that were found, and of those that were read the share that is right. A bar that was split in
    # two loses its notes, and not those of every bar after it.
    def found(read, known)
      same = known
        .reduce([0] * (read.size + 1)) { |before, notes|
          read.each_with_index.reduce([0]) { |row, (others, index)|
            row << [row.last, before[index + 1], before[index] + (notes & others).size].max
          }
        }
        .last
      [same.fdiv(known.sum(&:size)), same.fdiv(read.sum(&:size))]
    end

    it "reads a clean page from a PDF, note for note" do
      known = Source.open("#{folder}/horetzky-march.mid").song
      read = Source.open("#{folder}/horetzky-march.pdf").song

      expect(read.measures.size).to eq(known.measures.size)
      expect(found(bars(read), bars(known))).to all(be >= 0.97)
    end

    # The pages are written an octave above what sounds, as guitar music is.
    {"capriccio" => [24, 0.95], "romanze" => [26, 0.9]}.each do |name, (count, share)|
      it "reads #{name}, which was printed in the 1840s, bar by bar" do
        known = bars(Source.open("#{folder}/mertz-#{name}.mid").song)
        read = bars(Source.open("#{folder}/mertz-#{name}.png").song, by: -OCTAVE)

        expect(read.size).to be_within(1).of(count)
        expect(found(read, known.first(count))).to all(be >= share)
      end
    end

    it "makes a tab of a page that hands can play, with the command" do
      in_folder do |place|
        page = File.join(place, "march.pdf")
        FileUtils.cp("#{folder}/horetzky-march.pdf", page)
        score, tab = %w[read.musicxml march.json].map { |name| File.join(place, name) }

        expect(run(page, "--score", score, "-o", tab)).to match([0, /Difficulty/, ""])
        expect(Scores::Score.new(score).bars.size).to eq(12)
        expect(JSON.parse(File.read(tab)).fetch("steps").size).to be > 60
      end
    end
  end
end
